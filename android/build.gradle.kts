allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    val p = this
    p.plugins.withId("com.android.library") {
        try {
            val androidExt = p.extensions.findByName("android")
            if (androidExt != null) {
                val getNamespace = androidExt.javaClass.methods.find { it.name == "getNamespace" }
                val currentNamespace = getNamespace?.invoke(androidExt) as? String
                if (currentNamespace.isNullOrEmpty()) {
                    val manifestFile = p.file("src/main/AndroidManifest.xml")
                    if (manifestFile.exists()) {
                        val manifestXml = manifestFile.readText()
                        val match = Regex("package=\"([^\"]+)\"").find(manifestXml)
                        if (match != null) {
                            val setNamespace = androidExt.javaClass.methods.find { it.name == "setNamespace" }
                            setNamespace?.invoke(androidExt, match.groupValues[1])
                        }
                    }
                }
            }
        } catch (e: Exception) {}
    }
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
