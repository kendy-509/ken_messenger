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
