plugins {
    id("com.google.gms.google-services") version "4.4.3" apply false
}

allprojects {
    buildscript {
        repositories {
            maven {
                url = uri("https://maven.aliyun.com/repository/google")
            }
            maven {
                url = uri("https://maven.aliyun.com/repository/central")
            }
            maven {
                url = uri("https://maven.aliyun.com/repository/public")
            }
            google()
            mavenCentral()
        }
    }
    repositories {
        maven {
            url = uri("https://maven.aliyun.com/repository/google")
        }
        maven {
            url = uri("https://maven.aliyun.com/repository/central")
        }
        maven {
            url = uri("https://maven.aliyun.com/repository/public")
        }
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")

    // إزالة package= من AndroidManifest للمكتبات القديمة (مثل isar_flutter_libs)
    // لأن AGP 8+ يعتمد على namespace في build.gradle ويظهر Recommendation إن بقي package=
    val manifestFile = file("${project.projectDir}/src/main/AndroidManifest.xml")
    if (manifestFile.exists()) {
        val original = manifestFile.readText()
        val stripped = original.replace(Regex("""\s+package="[^"]*""""), "")
        if (stripped != original) {
            try {
                manifestFile.writeText(stripped)
            } catch (_: Exception) {
                // قد يكون الـ pub-cache للقراءة فقط في بعض البيئات
            }
        }
    }

    // 🟢 دالة لتطبيق التعديلات الإجبارية (رفع الـ SDK وإصلاح الـ Namespace)
    val configureAndroid: (Project) -> Unit = { proj ->
        val androidExt = proj.extensions.findByName("android")
        if (androidExt != null) {
            // 1. إجبار المكتبات على استخدام compileSdk حديث
            try {
                androidExt.javaClass.getMethod("setCompileSdk", Int::class.java).invoke(androidExt, 36)
            } catch (e: Exception) {
                try {
                    androidExt.javaClass.getMethod("setCompileSdkVersion", Int::class.java).invoke(androidExt, 36)
                } catch (e2: Exception) {}
            }

            // 2. إصلاح مساحة الأسماء للمكتبات القديمة (يفضّل project.group مثل isar)
            try {
                val getNamespace = androidExt.javaClass.getMethod("getNamespace")
                val setNamespace = androidExt.javaClass.getMethod("setNamespace", String::class.java)
                if (getNamespace.invoke(androidExt) == null) {
                    val group = proj.group?.toString().orEmpty()
                    val namespace = when {
                        proj.name == "isar_flutter_libs" -> "dev.isar.isar_flutter_libs"
                        group.isNotBlank() && group != "unspecified" -> group
                        else -> "com.${proj.name.replace("-", "_")}"
                    }
                    setNamespace.invoke(androidExt, namespace)
                }
            } catch (e: Exception) {}
        }
    }

    // 🟢 التطبيق الآمن
    if (project.state.executed) {
        configureAndroid(this)
    } else {
        project.afterEvaluate {
            configureAndroid(this)
        }
    }

    // 🟢 إجبار المكتبات على النسخة المتوافقة
    configurations.all {
        resolutionStrategy {
            force("androidx.profileinstaller:profileinstaller:1.3.1")
        }
    }

    // 🟢 إيقاف مهام الفحص (Lint)
    tasks.configureEach {
        if (name.contains("lint", ignoreCase = true) || name.contains("generateReleaseLintModel", ignoreCase = true)) {
            enabled = false
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
