rootProject.name = "tractusx-edc-1.0-stack-runtimes"

dependencyResolutionManagement {
    repositories {
        mavenCentral()
    }
}

include(":superuser-seed")
include(":identity-hub")
include(":issuerservice")
include(":identity-hub-tck")
include(":issuerservice-tck")
include(":azure-dataplane")
include(":contract-definition-policies")
