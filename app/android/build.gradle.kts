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
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Lint của AGP 9.3 bị lỗi nội bộ (NoSuchMethodError trong JavaDocParser) khi chạy bằng JDK 17 trên mã Kotlin của
// webview_flutter_android. Chỉ bỏ qua module bên thứ ba này; lint của ứng dụng vẫn chạy.
subprojects {
    if (name == "webview_flutter_android") tasks.configureEach { if (name.startsWith("lintVitalAnalyze")) enabled = false }
}
