// Launchers of the upstream EDC 1.0 IdentityHub and IssuerService for the local Tractus-X EDC 1.0 stack.
// Built from the upstream BOMs with API key authentication (no OAuth2 IdP), SQL stores and HashiCorp Vault.
plugins {
    java
    alias(libs.plugins.shadow) apply false
}

subprojects {
    apply(plugin = "java")
    apply(plugin = "application")
    apply(plugin = "com.gradleup.shadow")

    java {
        toolchain {
            languageVersion.set(JavaLanguageVersion.of(21))
        }
    }
    configure<JavaApplication> {
        mainClass.set("org.eclipse.edc.boot.system.runtime.BaseRuntime")
    }
    configurations.all {
        exclude(group = "org.glassfish", module = "jakarta.json")
    }
    dependencies {
        constraints {
            // EDC 1.0 uses Jackson 3; Jackson 2 only comes in through third-party libraries, and 2.22.1 has HIGH
            // findings (fixed in 2.22.3). Same pin as the tractusx-edc edc-1.0 branch.
            add("runtimeOnly", "com.fasterxml.jackson.core:jackson-core:2.23.0")
            add("runtimeOnly", "com.fasterxml.jackson.core:jackson-databind:2.23.0")
        }
    }
    tasks.named<com.github.jengelman.gradle.plugins.shadow.tasks.ShadowJar>("shadowJar") {
        mergeServiceFiles()
        archiveFileName.set("${project.name}.jar")
        duplicatesStrategy = DuplicatesStrategy.INCLUDE
    }
}
