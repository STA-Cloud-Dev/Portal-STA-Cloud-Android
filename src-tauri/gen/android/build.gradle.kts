import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.10")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
    if (projectDir.toPath().toAbsolutePath().root != rootProject.projectDir.toPath().toAbsolutePath().root) {
        tasks.withType<KotlinCompile>().configureEach { incremental = false }
    }
}

tasks.register("clean").configure {
    delete("build")
}
