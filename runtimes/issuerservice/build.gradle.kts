dependencies {
    runtimeOnly(project(":superuser-seed"))
    runtimeOnly(libs.edc.bom.issuerservice)
    runtimeOnly(libs.edc.bom.issuerservice.sql)
    runtimeOnly(libs.edc.monitor.console)
    runtimeOnly(libs.bouncyCastle.bcprov)
}
