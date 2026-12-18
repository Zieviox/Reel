// Reel's Android app: SDL's Java side plus Reel (libmain.so) built by
// tools/android_build.sh. Same plugin versions as PromptPipe's build.
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "reel"
include(":app")
