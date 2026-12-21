allprojects { repositories { google(); mavenCentral() } }
val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)
subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects { project.evaluationDependsOn(":app") }
tasks.register<Delete>("clean") { delete(rootProject.layout.buildDirectory) }

// Lint vital AGP krache sou plugin yo (List.removeLast, Java 21)
// nan build release la (Build #42). Dezaktive tach lint vital la
// pou tout sou-pwoje; Analyze + tes yo rete verifikasyon an.
subprojects {
    tasks.matching { it.name == "lintVitalAnalyzeRelease" }.configureEach {
        enabled = false
    }
}

// file_picker 8.3.7 compileSdk 34, men flutter_plugin_android_lifecycle
// mande compileSdk >= 36 (checkReleaseAarMetadata echwe sou CI kote
// pub cache la pa patche). Fòse tout sou-pwoje bibliyotèk yo a 36.
subprojects {
    val forceCompileSdk36 = {
        if (plugins.hasPlugin("com.android.library")) {
            extensions.configure<com.android.build.gradle.LibraryExtension> {
                compileSdk = 36
            }
        }
    }
    if (state.executed) {
        forceCompileSdk36()
    } else {
        afterEvaluate { forceCompileSdk36() }
    }
}
