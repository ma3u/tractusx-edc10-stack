dependencies {
    runtimeOnly(project(":superuser-seed"))
    runtimeOnly(libs.edc.bom.identityhub)
    runtimeOnly(libs.edc.bom.identityhub.sql)
    runtimeOnly(libs.edc.monitor.console)
    runtimeOnly(libs.bouncyCastle.bcprov)
}
