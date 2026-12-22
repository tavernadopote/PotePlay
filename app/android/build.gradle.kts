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

// Diagnóstico CI: sem acesso ao log completo do Actions, a
// causa raiz da falha vira anotação (::error::) visível na
// página do run. Inofensivo em build local (só imprime).
gradle.buildFinished {
    val failure = this.failure
    if (failure != null) {
        var cause: Throwable? = failure
        val chain = mutableListOf<String>()
        while (cause != null && chain.size < 8) {
            chain.add("${cause.javaClass.simpleName}: ${cause.message}")
            cause = cause.cause
        }
        val text = chain.joinToString(" <- ")
            .replace("%", "%25").replace("\n", "%0A").replace("\r", "%0D")
        println("::error title=Falha Gradle PotePlay::$text")
    }
}
