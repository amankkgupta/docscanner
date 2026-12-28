allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// CameraX exposes CallbackToFutureAdapter in annotations on its API classes.
project(":camera_android_camerax") {
    pluginManager.withPlugin("com.android.library") {
        dependencies.add("compileOnly", "androidx.concurrent:concurrent-futures:1.1.0")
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
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
