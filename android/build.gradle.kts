plugins {
    id("com.google.gms.google-services") version "4.4.3" apply false
}

allprojects {
    repositories {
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
    
    // 🟢 دالة لتطبيق التعديلات الإجبارية (رفع الـ SDK وإصلاح الـ Namespace)
    val configureAndroid: (Project) -> Unit = { proj ->
        val androidExt = proj.extensions.findByName("android")
        if (androidExt != null) {
            // 1. إجبار المكتبات على استخدام compileSdk 35 لدعم أندرويد 15 (يحل مشكلة connectivity_plus)
            try {
                androidExt.javaClass.getMethod("setCompileSdk", Int::class.java).invoke(androidExt, 36)
            } catch (e: Exception) {
                try {
                    androidExt.javaClass.getMethod("setCompileSdkVersion", Int::class.java).invoke(androidExt, 36)
                } catch (e2: Exception) {}
            }
            
            // 2. إصلاح مساحة الأسماء للمكتبات القديمة
            try {
                val getNamespace = androidExt.javaClass.getMethod("getNamespace")
                val setNamespace = androidExt.javaClass.getMethod("setNamespace", String::class.java)
                if (getNamespace.invoke(androidExt) == null) {
                    setNamespace.invoke(androidExt, "com.${proj.name.replace("-", "_")}")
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