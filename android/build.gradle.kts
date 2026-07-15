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

// -----------------------------------------------------------------
// Register `afterEvaluate` overrides FIRST — this block MUST come
// before the second `subprojects { evaluationDependsOn(":app") }`
// block below. Otherwise every subproject is already evaluated by
// the time this callback is attached and Gradle throws
// `Cannot run Project.afterEvaluate(Action) when the project is
// already evaluated.`
//
// Some plugins in the transitive graph (e.g. flutter_plugin_android_lifecycle)
// require compileSdk >= 36. Older plugin releases hard-code 34 and
// then Gradle's CheckAarMetadata aborts the build.  This forces
// every android library subproject to align with the app's compileSdk.
// -----------------------------------------------------------------
subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    afterEvaluate {
        extensions
            .findByType(com.android.build.gradle.LibraryExtension::class.java)
            ?.apply {
                if ((compileSdk ?: 0) < 36) {
                    compileSdk = 36
                }
            }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
