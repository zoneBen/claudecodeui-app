// GitHub-hosted runners share egress IPs, so Maven Central occasionally answers
// with HTTP 429 (Too Many Requests), which aborts Gradle dependency resolution.
//
// Resolve artifacts from Google's Maven Central mirror first, keeping the
// standard repositories as fallbacks. This init script is installed into
// $GRADLE_USER_HOME/init.d by the Android CI job, so it never affects local or
// production builds unless explicitly enabled.

private val mavenCentralMirror = "https://maven-central.storage-download.googleapis.com/maven2/"

beforeSettings {
    pluginManagement.repositories {
        maven(mavenCentralMirror)
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    dependencyResolutionManagement.repositories {
        maven(mavenCentralMirror)
        google()
        mavenCentral()
    }
}
