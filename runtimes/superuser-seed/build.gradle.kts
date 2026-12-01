// Creates the API key superuser of IdentityHub/IssuerService at startup. EDC 1.0 removed this seeding from
// IdentityHub (the launchers built from the plain BOMs have no admin account otherwise).
dependencies {
    compileOnly(libs.edc.spi.core)
    compileOnly(libs.edc.spi.ih.participantcontext)
}
