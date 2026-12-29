import AVFoundation
import Metal

final class MaskInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange, enablePostProcessing = false, containsTweening = true, requiredSourceTrackIDs: [NSValue]?, passthroughTrackID = kCMPersistentTrackID_Invalid
    /// Corner and size of the two parts, 0 to 1, and half a pixel of the video. The shader stays that far inside, so the parts do not run into each other
    let parts: [SIMD4<Float>]
    init(time: CMTimeRange, track: CMPersistentTrackID, size: CGSize, color: CGRect, mask: CGRect?) {
        timeRange = time; requiredSourceTrackIDs = [NSNumber(value: track)]
        func f(_ r: CGRect) -> SIMD4<Float> { SIMD4(Float(r.minX / size.width), Float(r.minY / size.height), Float(r.width / size.width), Float(r.height / size.height)) }
        parts = [f(color), mask.map(f) ?? SIMD4(0, 0, 0, 0), SIMD4(Float(0.5 / size.width), Float(0.5 / size.height), mask == nil ? 0 : 1, 0)]
    }
}

/// Joins the colours of each decoded picture with their mask. One small draw on the graphics chip, on AVFoundation's own queue.
/// The shader is fixed and part of the app: a film only ever brings pictures.
final class MaskCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferMetalCompatibilityKey as String: true]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
    private struct Tools: @unchecked Sendable { let queue: MTLCommandQueue, state: MTLRenderPipelineState, cache: CVMetalTextureCache }
    // made once for the whole app, the first time a film needs it
    private static let tools: Tools? = {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let l = try? d.makeLibrary(source: shader, options: nil) else { return nil }
        let p = MTLRenderPipelineDescriptor(); p.vertexFunction = l.makeFunction(name: "corner"); p.fragmentFunction = l.makeFunction(name: "film"); p.colorAttachments[0].pixelFormat = .bgra8Unorm
        var c: CVMetalTextureCache?; CVMetalTextureCacheCreate(nil, nil, d, nil, &c)
        guard let s = try? d.makeRenderPipelineState(descriptor: p), let c else { return nil }
        return Tools(queue: q, state: s, cache: c)
    }()

    func renderContextChanged(_ c: AVVideoCompositionRenderContext) {}

    func startRequest(_ r: AVAsynchronousVideoCompositionRequest) {
        guard let t = Self.tools, let how = r.videoCompositionInstruction as? MaskInstruction, let id = r.sourceTrackIDs.first?.int32Value, let src = r.sourceFrame(byTrackID: id), let dst = r.renderContext.newPixelBuffer(),
              let y = Self.texture(src, 0, .r8Unorm, t), let c = Self.texture(src, 1, .rg8Unorm, t), let o = Self.texture(dst, nil, .bgra8Unorm, t),
              let yt = CVMetalTextureGetTexture(y), let ct = CVMetalTextureGetTexture(c), let ot = CVMetalTextureGetTexture(o), let b = t.queue.makeCommandBuffer() else { return r.finish(with: GertieError.unreadable) }
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = ot; pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        guard let e = b.makeRenderCommandEncoder(descriptor: pass) else { return r.finish(with: GertieError.unreadable) }
        e.setRenderPipelineState(t.state); e.setFragmentTexture(yt, index: 0); e.setFragmentTexture(ct, index: 1); e.setFragmentBytes(how.parts, length: 48, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
        nonisolated(unsafe) let keep = (y, c, o, dst); let request = r // the textures must live until the chip is done
        b.addCompletedHandler { done in withExtendedLifetime(keep) { if done.status == .completed { request.finish(withComposedVideoFrame: keep.3) } else { request.finish(with: done.error ?? GertieError.unreadable) } } }
        b.commit()
    }

    private static func texture(_ p: CVPixelBuffer, _ plane: Int?, _ f: MTLPixelFormat, _ t: Tools) -> CVMetalTexture? {
        var o: CVMetalTexture?; let w = plane.map { CVPixelBufferGetWidthOfPlane(p, $0) } ?? CVPixelBufferGetWidth(p), h = plane.map { CVPixelBufferGetHeightOfPlane(p, $0) } ?? CVPixelBufferGetHeight(p)
        CVMetalTextureCacheCreateTextureFromImage(nil, t.cache, p, nil, f, w, h, plane ?? 0, &o); return o
    }

    // bt709 numbers of video, 16 to 235, back to colours. Just under solid counts as solid, just over clear as clear
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct P { float4 at [[position]]; float2 p; };
    vertex P corner(uint i [[vertex_id]]) { float2 q = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(q, 0, 1), float2(q.x * .5 + .5, .5 - q.y * .5) }; }
    float2 inside(float4 r, float2 p, float2 h) { return clamp(r.xy + p * r.zw, r.xy + h, r.xy + r.zw - h); }
    fragment float4 film(P in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]], constant float4 *r [[buffer(0)]]) {
      constexpr sampler s(filter::linear, address::clamp_to_edge);
      float2 a = inside(r[0], in.p, r[2].xy);
      float l = (y.sample(s, a).r - 16. / 255.) * 255. / 219.; float2 u = (c.sample(s, a).rg - 128. / 255.) * 255. / 224.;
      float3 rgb = saturate(float3(l + 1.5748 * u.y, l - .1873 * u.x - .4681 * u.y, l + 1.8556 * u.x));
      float solid = r[2].z < .5 ? 1. : saturate(((y.sample(s, inside(r[1], in.p, r[2].xy)).r - 16. / 255.) * 255. / 219. - .01) / .98);
      return float4(rgb * solid, solid);
    }
    """
}
