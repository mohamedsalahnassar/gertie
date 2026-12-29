import CoreVideo
import Metal

/// Joins the colours of a decoded picture with their mask: one small draw on the graphics chip.
/// The shader is fixed and part of the app: a film only ever brings pictures.
final class Painter {
    private struct Tools: @unchecked Sendable { let device: MTLDevice, queue: MTLCommandQueue, state: MTLRenderPipelineState }
    // made once for the whole app, the first time a film needs it
    private static let tools: Tools? = {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let l = try? d.makeLibrary(source: shader, options: nil) else { return nil }
        let p = MTLRenderPipelineDescriptor(); p.vertexFunction = l.makeFunction(name: "corner"); p.fragmentFunction = l.makeFunction(name: "film"); p.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let s = try? d.makeRenderPipelineState(descriptor: p) else { return nil }
        return Tools(device: d, queue: q, state: s)
    }()
    /// Corner and size of the two parts, 0 to 1, in the upright picture. Half a pixel of it: the shader stays that far inside, so the parts do not run into each other. How it is turned. How its numbers become colours
    private let parts: [SIMD4<Float>], pool: CVPixelBufferPool, cache: CVMetalTextureCache
    /// The numbers of a film are those of sRGB, like the app's own colours. A plain video may say something else
    let space: CGColorSpace

    /// A film that was made for this has the colours of HDTV; for a plain video the file knows better
    convenience init(_ tag: GertieTag, _ strip: Strip, plain: Bool) throws { try self.init(tag, width: strip.across, height: strip.down, turned: strip.turned, matrix: plain ? strip.matrix : 1, space: plain ? strip.space : nil) }

    init(_ tag: GertieTag, width: Int, height: Int, turned: Int = 0, matrix: Int = 1, space: CGColorSpace? = nil) throws {
        self.space = space ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let (r, b): (Float, Float) = [5: (0.299, 0.114), 6: (0.299, 0.114), 9: (0.2627, 0.0593)][matrix] ?? (0.2126, 0.0722), g = 1 - r - b
        let w = Float(width), h = Float(height), box = tag.color ?? CGRect(x: 0, y: 0, width: width, height: height)
        func f(_ r: CGRect) -> SIMD4<Float> { SIMD4(Float(r.minX) / w, Float(r.minY) / h, Float(r.width) / w, Float(r.height) / h) }
        parts = [f(box), tag.mask.map(f) ?? .zero, SIMD4(0.5 / w, 0.5 / h, tag.mask == nil ? 0 : 1, Float(turned)), SIMD4(2 - 2 * r, 2 * b * (1 - b) / g, 2 * r * (1 - r) / g, 2 - 2 * b)]
        let how: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey: Int(box.width), kCVPixelBufferHeightKey: Int(box.height), kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
        var p: CVPixelBufferPool?; CVPixelBufferPoolCreate(nil, nil, how as CFDictionary, &p); var c: CVMetalTextureCache?; if let d = Self.tools?.device { CVMetalTextureCacheCreate(nil, nil, d, nil, &c) }
        guard let p, let c else { throw GertieError.unreadable }; pool = p; cache = c
    }

    func paint(_ src: CVPixelBuffer) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let t = Self.tools, let dst = made, let y = texture(src, 0, .r8Unorm), let c = texture(src, 1, .rg8Unorm), let o = texture(dst, nil, .bgra8Unorm),
              let yt = CVMetalTextureGetTexture(y), let ct = CVMetalTextureGetTexture(c), let ot = CVMetalTextureGetTexture(o), let b = t.queue.makeCommandBuffer() else { throw GertieError.unreadable }
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = ot; pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        guard let e = b.makeRenderCommandEncoder(descriptor: pass) else { throw GertieError.unreadable }
        e.setRenderPipelineState(t.state); e.setFragmentTexture(yt, index: 0); e.setFragmentTexture(ct, index: 1); e.setFragmentBytes(parts, length: 64, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding(); b.commit(); b.waitUntilCompleted() // on the film's own queue, never on the main thread
        withExtendedLifetime((y, c, o)) {}
        guard b.status == .completed else { throw GertieError.unreadable }
        CVBufferSetAttachment(dst, kCVImageBufferCGColorSpaceKey, space, .shouldPropagate)
        return dst
    }

    private func texture(_ p: CVPixelBuffer, _ plane: Int?, _ f: MTLPixelFormat) -> CVMetalTexture? {
        var o: CVMetalTexture?; let w = plane.map { CVPixelBufferGetWidthOfPlane(p, $0) } ?? CVPixelBufferGetWidth(p), h = plane.map { CVPixelBufferGetHeightOfPlane(p, $0) } ?? CVPixelBufferGetHeight(p)
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, f, w, h, plane ?? 0, &o); return o
    }

    // the numbers of video, 16 to 235, back to colours. Just under solid counts as solid, just over clear as clear. The colour plane is half as fine, so half a pixel of it is a whole one of the film
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct P { float4 at [[position]]; float2 p; };
    vertex P corner(uint i [[vertex_id]]) { float2 q = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(q, 0, 1), float2(q.x * .5 + .5, .5 - q.y * .5) }; }
    float2 inside(float4 r, float2 p, float2 h) { return clamp(r.xy + p * r.zw, r.xy + h, r.xy + r.zw - h); }
    float2 lying(float2 q, float turned) { return turned == 90 ? float2(q.y, 1 - q.x) : turned == 180 ? 1 - q : turned == 270 ? float2(1 - q.y, q.x) : q; }
    fragment float4 film(P in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]], constant float4 *r [[buffer(0)]]) {
      constexpr sampler s(filter::linear, address::clamp_to_edge);
      float w = r[2].w; float2 a = lying(inside(r[0], in.p, r[2].xy), w);
      float l = (y.sample(s, a).r - 16. / 255.) * 255. / 219.; float2 u = (c.sample(s, lying(inside(r[0], in.p, r[2].xy * 2), w)).rg - 128. / 255.) * 255. / 224.;
      float3 rgb = saturate(float3(l + r[3].x * u.y, l - r[3].y * u.x - r[3].z * u.y, l + r[3].w * u.x));
      float solid = r[2].z < .5 ? 1. : saturate(((y.sample(s, lying(inside(r[1], in.p, r[2].xy), w)).r - 16. / 255.) * 255. / 219. - .01) / .98);
      return float4(rgb * solid, solid);
    }
    """
}
