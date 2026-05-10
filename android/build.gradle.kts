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

plugins {
  // ...

  // Add the dependency for the Google services Gradle plugin
  id("com.google.gms.google-services") version "4.4.3" apply false

}
// أضف هذا الجزء في نهاية الملف تماماً
// أضف هذا الجزء في نهاية الملف بدلاً من الكود السابق
subprojects {
    pluginManager.withPlugin("com.android.library") {
        val android = project.extensions.getByName("android")
        try {
            // استخدام الـ Reflection لتعيين الـ namespace للمكتبات التي تفتقر إليه
            val getNamespace = android.javaClass.getMethod("getNamespace")
            val setNamespace = android.javaClass.getMethod("setNamespace", String::class.java)
            
            if (getNamespace.invoke(android) == null) {
                // تعيين اسم حزمة افتراضي يعتمد على اسم المكتبة
                val defaultNamespace = "com.${project.name.replace("-", "_")}"
                setNamespace.invoke(android, defaultNamespace)
            }
        } catch (e: Exception) {
            // تخطي في حال عدم التوافق
        }
    }
}