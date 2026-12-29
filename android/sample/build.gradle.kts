plugins { id("com.android.application") }

// the films of the repository with their list, and the odd files the tests use
val films = tasks.register<Sync>("films") {
    into(layout.buildDirectory.dir("films")); from("../../films") { include("films.json", "files/*.mp4"); exclude("**/.*") }
    from("../../ios/Tests/GertieTests/Films") { include("plain.mp4", "steps.mp4", "newer.mp4", "cut-off.mp4"); into("odd") }
}
tasks.named("preBuild") { dependsOn(films) }

android {
    namespace = "dev.gertie.sample"
    compileSdk = 37
    // 36: on the emulator of Android 17, apps for 37 cannot use the video decoder, only the slow one. See references/android.md
    defaultConfig { applicationId = "dev.gertie.sample"; minSdk = 24; targetSdk = 36; versionCode = 2; versionName = "2.0.0" }
    // speed only means something in a release build. This one is signed with the debug key so that it can be installed for tests
    buildTypes { release { isMinifyEnabled = false; signingConfig = signingConfigs.getByName("debug") } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    androidResources { noCompress += "mp4" }
    sourceSets["main"].assets.directories += layout.buildDirectory.dir("films").get().asFile.path
}

dependencies { implementation(project(":gertie")) }
