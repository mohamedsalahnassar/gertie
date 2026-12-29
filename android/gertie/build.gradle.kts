plugins { id("com.android.library"); `maven-publish` }

group = "com.github.mohamedsalahnassar"
version = System.getenv("VERSION") ?: "2.0.0"

android {
    namespace = "dev.gertie"
    compileSdk = 37
    defaultConfig { minSdk = 24; testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner" }
    sourceSets["androidTest"].assets.srcDirs("../../ios/Tests/GertieTests/Films", "../../films/files")
    testOptions { targetSdk = 36; animationsDisabled = false }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    testOptions { unitTests.isReturnDefaultValues = true }
    publishing { singleVariant("release") { withSourcesJar() } }
}

// the player only: no user interface, no streaming, no network
dependencies {
    implementation("androidx.media3:media3-exoplayer:1.11.2")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("junit:junit:4.13.2")
}

publishing { publications { register<MavenPublication>("release") { artifactId = "gertie"; afterEvaluate { from(components["release"]) } } } }
