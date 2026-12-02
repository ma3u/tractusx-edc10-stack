# fix(auth): accept VCDM 2.0 presentations and status lists in the directory API

## WHAT

- The directory authentication picks the presentation format from the presentation's data model version and registers
  the VCDM 2.0 JOSE verifier next to the JWT verifier. VCDM 1.1 JWT presentations are verified as before.
- `Vcdm20BitstringStatusListRevocationService` reads status list credentials secured as VCDM 2.0 JOSE
  (`application/vc+jwt`): it takes the `vc` claim when there is one, and the JWT claim set otherwise.
- `edc.iam.presentation.binding.required` (default `false`) decides whether a VCDM 2.0 presentation must carry an audience.

## WHY

Connectors and IdentityHub on EDC 1.0 present VCDM 2.0 credentials (enveloped, JOSE), and IssuerService 1.0 serves
its status lists the same way. BDRS rejected those presentations with "No verifier could handle the input data", and
its revocation check failed with a `NullPointerException`, because it only read the `vc` claim. So no EDC 1.0
participant could read the directory.

## FURTHER NOTES

- Tested against IdentityHub and IssuerService 1.0.0-RC8 and three EDC 1.0.0-RC8 connectors (Docker Compose), next to
  the unit tests in this PR.
- The checks for VCDM 1.1 presentations are unchanged.
