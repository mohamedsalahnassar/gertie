plugins { id("com.android.application") }

android {
    namespace = "dev.gertie.sample"
    compileSdk = 37
    // 36: on the emulator of Android 17, apps for 37 cannot use the video decoder, only the slow one. See references/android.md
    defaultConfig { applicationId = "dev.gertie.sample"; minSdk = 24; targetSdk = 36; versionCode = 1; versionName = "1.0" }
    // speed only means something in a release build. This one is signed with the debug key so that it can be installed for tests
    buildTypes { release { isMinifyEnabled = false; signingConfig = signingConfigs.getByName("debug") } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    androidResources { noCompress += "mp4" }
    // the examples of the repository, and two of the files the tests use
    sourceSets["main"].assets.directories += listOf("../../films/files", "../../ios/Tests/GertieTests/Films")
}

dependencies { implementation(project(":gertie")) }
