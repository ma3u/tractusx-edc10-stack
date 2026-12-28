# Contribution plan: Eclipse Tractus-X on Eclipse EDC 1.0

**What this plan is for.** Eclipse EDC 1.0 is a new product, not an update, and every Tractus-X connector has to move
to it. I ported Tractus-X EDC to EDC 1.0 and built a test stack around it. This plan says which parts of that work I
give back to which Eclipse project, in which order, and what the maintainers have to decide first. The core of it is
the **Tractus-X profile**: Catena-X as configuration of the upstream EDC control plane, instead of control plane code of
its own. The Tractus-X data plane has to be on EDC 1.0 before Tractus-X can switch.
The Industry Core tests (TestLab, Industry Core Hub) and the Bruno collections come along as evidence and as
contributions of their own. Everything goes upstream as a **Sopra Steria contribution** under Apache 2.0, see
[Sopra Steria as the contributor](#sopra-steria-as-the-contributor).

**How it started: the Eclipse Tractus-X Community Days** (7th edition, ARENA2036 Stuttgart, 3–4 Dec 2026).

- I hacked on the port of Tractus-X EDC to EDC 1.0 (then release candidate 8) and showed it running as a whole data
  space on one laptop and in GitHub Actions: [the presentation](https://ma3u.github.io/tractusx-edc10-stack/).
- In Lars Geyer-Blaumeiser's EDC workshop the maintainers laid out their roadmap to EDC 1.0 (four steps; see
  [Wave 2](#wave-2-the-edc-10-migration-as-the-tractus-x-profile-agree-first)).
- In the workshop "One green check for every product" I wrote an end-to-end test for the Industry Core Hub. It found
  bugs in the hub, fixed the same day; the hub fixes are wave 1, items 3–5.
- A live check showed that one Bruno collection serves both the workshop's EDC 0.12 systems and the EDC 1.0 stack
  (item 20).

**Since then:**

- 7 Dec: Lars pointed out that the work belongs to my employer, so it goes upstream as a Sopra Steria contribution;
  approved by Sopra Steria Germany on 18 Dec.
- 9 and 14 Dec: the Eclipse EDC core team recommended the Tractus-X profile (Enrico Risa, see below).
- 18 Dec: Eclipse EDC 1.0.0 released; my fork, the stack and the profile moved to it by 20 Dec.
- 20 Dec: decision for the profile instead of a Tractus-X EDC release, and
  [tractusx-edc discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217) to agree it with
  the maintainers.
- 23 Dec: Lars answered my proposal by mail. The direction is reasonable; the backported data plane is a prerequisite;
  the profile has to pass the end-to-end tests of Tractus-X EDC; release dates matter less than agreeing on the steps.
  This page follows that since 24 Dec.

**Status 25 Dec 2026.** The work sits in public forks and repos of `ma3u`. Upstream so far:

- [bpn-did-resolution-service#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (item 2)
  is open and waits for review. Since 18 Dec its commits carry the Sopra Steria address and headers, and all checks
  are green, `eclipsefdn/eca` included.
- From the move to EDC 1.0.0 (19 Dec): IdentityHub's TCK tests fail with DCP TCK 1.3.0
  ([IdentityHub#1388](https://github.com/eclipse-edc/IdentityHub/issues/1388), open; the fix
  [IdentityHub#1389](https://github.com/eclipse-edc/IdentityHub/pull/1389) was closed from my account on 20 Dec,
  not merged and without a review), and
  DCP TCK 1.3.0 declares an unused Titanium JSON-LD 2.0.0 that breaks runtimes embedding the TCK
  ([dcp-tck#257](https://github.com/eclipse-dataspacetck/dcp-tck/issues/257), open).
- [tractusx-edc#3198](https://github.com/eclipse-tractusx/tractusx-edc/pull/3198) (item 24) was closed by Lars on
  18 Dec: [#3210](https://github.com/eclipse-tractusx/tractusx-edc/pull/3210) makes it obsolete, and he prefers to
  drop DSP 0.8 altogether ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)).
- **The recommendation of a Tractus-X profile came from the Eclipse EDC core team.** Enrico Risa ([wolf4ood](https://github.com/wolf4ood)) answered my
  question in [Connector discussion #6341](https://github.com/eclipse-edc/Connector/discussions/6341) on 9 Dec (it is
  the intended shape for EDC 1.0) and opened #6345–#6347, all fixed in 1.0.0. I spoke with the core team on 14 Dec;
  Enrico is the single point of contact on their side.
- **Opened 20 Dec:** [tractusx-edc discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217)
  (Connector Special Interest Group), the migration to Eclipse EDC 1.0 with the profile, addressed to the code owners
  and the Connector SIG.
- **No target release.** The contributor circle agrees on the steps and their order; the migration ships when it is
  ready. A sig-release planning item is optional (Lars, 23 Dec). See [Release timing](#release-timing).
- **My proposal, 20 Dec, made precise on 24 Dec: Tractus-X maintains no control plane code of its own.** Settings and
  policies are the Tractus-X profile on the upstream EDC control plane. Where extensions are needed, Tractus-X builds a
  thin image: the upstream BOM plus these extensions ([the approach](#the-approach-the-tractus-x-profile)). My
  Tractus-X EDC fork stays the test reference and the source of findings.
- **Prerequisite: the data plane.** Without a Tractus-X data plane on EDC 1.0 there is no switch (item 29).
- **Acceptance: the end-to-end tests of Tractus-X EDC** pass on the profile (item 28). State 25 Dec: 50 of 58 control plane tests, [results](tractusx-profile/e2e/RESULTS.md).
- Two issues on the upstream image, opened 9 Dec:
  [eclipse-cfm/platform-images#26](https://github.com/eclipse-cfm/platform-images/issues/26) (health check) and
  [#27](https://github.com/eclipse-cfm/platform-images/issues/27) (DSP settings for the virtual control plane).

The presentation of the same work: [EDC 0.x to 1.0, Tractus-X Community Days](https://ma3u.github.io/tractusx-edc10-stack/).

![Roadmap of the migration to Eclipse EDC 1.0.0 in Tractus-X, as steps without dates: done in December 2026, fork, stack and profile on EDC 1.0.0; 1 agree on the steps; 2 run the Tractus-X EDC end-to-end tests on the profile; 3 the data plane on EDC 1.0; 4 switch to the profile and the thin image; 5 members upgrade while Tractus-X EDC 0.x stays supported. Wave 1 runs independently, waves 3 and 4 follow](presentation/img/migration-roadmap.svg)

**Find all of it on GitHub:**
- [my 12 repositories and forks](https://github.com/search?q=owner%3Ama3u+topic%3Aedc-1-0-0+fork%3Atrue&type=repositories)
  (topic `edc-1-0-0`);
- [issues and PRs in them](https://github.com/search?q=user%3Ama3u+label%3Aedc-1.0.0&type=issues) (label `edc-1.0.0`);
- [my issues and PRs upstream](https://github.com/search?q=author%3Ama3u+created%3A%3E%3D2026-12-01+org%3Aeclipse-tractusx+org%3Aeclipse-edc+org%3Aeclipse-dataspacetck+org%3Aeclipse-cfm&type=issues)
  since 1 Dec 2026 (external contributors can't label in the Eclipse repositories).

## Terms

"Upstream" depends on where you stand, so this page always names it:

- **Upstream Eclipse EDC:** [eclipse-edc](https://github.com/eclipse-edc) (Connector, IdentityHub, IssuerService).
  It is the upstream of Tractus-X EDC.
- **Upstream Tractus-X EDC:** [eclipse-tractusx/tractusx-edc](https://github.com/eclipse-tractusx/tractusx-edc),
  downstream of Eclipse EDC and the upstream of my fork. The other `eclipse-tractusx` repositories (BDRS, TestLab,
  SDK, Industry Core Hub, umbrella, starter kit) are **upstream Tractus-X** in the same sense.
- **My forks:** the `ma3u` repositories, the private downstream of Tractus-X EDC. The code is there today.

## Principles

- **Small PRs, one topic each.** No single "EDC 1.0" mega PR.
- **Issue or discussion before code** where the maintainers have to decide something: a migration, a new API dialect, a new place for collections.
- **Independent pieces go first.** Whatever works on today's releases can be reviewed now. Whatever needs EDC 1.0 waits for the migration decision.
- **Every commit is signed off** (`git commit -s`) by `Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>`,
  the address that holds the ECA. The `eclipsefdn/eca` check must be green.
- **Every touched file names Sopra Steria** in its license header (below).

## Sopra Steria as the contributor

The work relates to professional work on data spaces, so the IP belongs to Sopra Steria (Lars Geyer-Blaumeiser's mail
of 7 Dec, Sopra Steria Open Source Policy sections 4.2 and 4.4). Agreed with the Group OSPO (meeting and mail of
15 Dec, Sébastien Dinot):

- **Contributor and licence:** Sopra Steria contributes to Eclipse under Apache 2.0. The decision lies with the German
  legal entity: Sopra Steria Germany, through the CTO Germany (Ganen Sethupathy).
- **Address:** commits, sign-off and the ECA use the professional address `matthias.buchhorn@sopra.com`, not the
  private address. The Eclipse Foundation signs one ECA per person, tied to the professional address.
- **Headers:** the copyright holder is Sopra Steria, the author may be named. In Tractus-X syntax
  (`Copyright (c) <year> <legal entity>`):
  - a changed upstream file gets one more line: `Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/`;
  - a new file gets that line next to `Contributors to the Eclipse Foundation`, plus
    `Author: Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>`.
  - [tools/sopra-steria-header.py](tools/sopra-steria-header.py) does both, idempotently, and runs as the exec step of
    `git rebase <base> -x ...` over a branch.
  - tractusx-edc's checkstyle header (`resources/java.header`, for `.java` and `.kts`) allows only copyright lines
    before the NOTICE paragraph, so the `Author:` line fails `checkstyleMain` there. New files in the fork carry the
    Sopra Steria copyright line without the author line (since 20 Dec); the tool must skip the author line for
    tractusx-edc before the wave 2 rewrite.
- **No further paperwork:** the Group OSPO confirmed by phone that the approval of Sopra Steria Germany (18 Dec) is
  all it needs; no contribution request forms. If the Eclipse Foundation asks for a company CLA, it goes to the agency
  manager with the Group OSPO in copy.
- **No warranty:** it is a free contribution, see [Warranty and liability](#warranty-and-liability).
- **Cooperation:** Sopra Steria is interested in working with the community in funded projects, e.g. IPCEI-AI and
  Dataspace Hub Germany.

State, 20 Dec:

| Step | State |
|---|---|
| Wave 1 branches re-authored and headers added (items 1–5, see [contrib/](contrib/README.md)) | done; pushed to the forks (18 Dec), old heads kept locally as `refs/backup/web-de/<branch>` |
| `matthias.buchhorn@sopra.com` on the Eclipse account, ECA valid, GitHub `ma3u` linked; the address verified on GitHub | done 18 Dec (ECA 3.1 valid until 18 Dec 2029) |
| Approval by Sopra Steria Germany | given 18 Dec by Ganen Sethupathy (CTO Germany) |
| Further OSPO steps | none: the approval is enough (Group OSPO, by phone) |
| Push the rewritten branches, revalidate `eclipsefdn/eca` on #560 | done 18 Dec: all checks of #560 green |
| Wave 2: move the fork to the final EDC 1.0 release, then contribute | EDC 1.0.0 released 18 Dec; fork and stack on 1.0.0 (branches `edc-1.0.0`), checks in [issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2). 20 Dec: connectors on PostgreSQL and Vault (three fixes in the fork), TestLab, ICHub and the Bruno collections re-run; CI run #48 green on 21 Dec |

The ECA check on #560 is green, and everything in wave 1 is opened upstream (25 Dec; items 30–32 on 26 Dec). It now waits for reviews and answers.

## Warranty and liability

This applies to everything on this page: pull requests, issues, drafts, the forks and the code behind them.

- **"As is".** The code is contributed under the Apache License 2.0. Under its section 7 it is provided "AS IS",
  without warranties or conditions of any kind. Under its section 8 no contributor is liable for damages from its use,
  unless applicable law requires it or it was agreed in writing.
- **No commitment to support or maintain.** Neither Sopra Steria nor I commit to support, fix or maintain what is
  contributed, or to deliver the open items of this plan by a date.
- **Test results are not a certification.** The results on this page describe what I saw on the versions named. They
  are not a statement of conformance to Catena-X standards, and they don't replace the projects' own release tests.
- **After the merge** the committers of each project are responsible for the code, under the Eclipse Foundation's
  governance. Adopters run it at their own risk.
- **Anything beyond that needs an agreement.** Support, long-term maintenance or a migration for members is possible
  only under a separate agreement with Sopra Steria (see Cooperation above).

## What I contribute: pull requests, issues and branches

Everything in these tables is covered by the Sopra Steria Germany approval of 18 Dec. Before a piece goes upstream, two
things must hold: its commits are authored and signed off as `matthias.buchhorn@sopra.com`, and every touched file
carries the Sopra Steria copyright line. Checked 20 Dec
against the forks and upstream.

**Audit, 20 Dec** (every commit and every touched file of the six branches marked "Sopra Steria" below):
- **Commits:** all 7 commits are authored and committed as `Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>` and
  signed off with that address, with no other sign-off and no tool attribution. The heads of #560 (`f12ab9c`) and
  #1389 (`a5f013f`) are these commits.
- **Headers:** every new file has `Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/`,
  `Copyright (c) 2026 Contributors to the Eclipse Foundation`, the author line and `SPDX-License-Identifier: Apache-2.0`.
  Every changed source file keeps its holders and adds the Sopra Steria line. TestLab's three new cases carry the
  note its `AGENTS.md` requires.
- **No header, as upstream:** `requirements.txt`, `.trivyignore`, `gradle/libs.versions.toml` (upstream has none
  in these files) and TestLab's `.tck` file, a zip of the YAML cases that carry the header.

**Opened upstream**

| # | Kind | Upstream (Eclipse project) | Branch in my fork | Commits as | State, 20 Dec | Next |
|---|---|---|---|---|---|---|
| 2 | PR | [bpn-did-resolution-service#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (Tractus-X) | `feat/vcdm2-presentations`, 2 commits | Sopra Steria | open, all checks green, no review yet; 14 commits behind `main`. 16 Dec, arnoweiss: CX-0149 has no VC 2.0 credentials yet. 20 Dec: AI use disclosed, IP review requested, description on EDC 1.0.0, answered arnoweiss (VCDM 1.1 unchanged; offered to wait for the SSI expert group) | wait for the expert group's decision and a committer for the IP review |
| - | issue and PR | [IdentityHub#1388](https://github.com/eclipse-edc/IdentityHub/issues/1388), [#1389](https://github.com/eclipse-edc/IdentityHub/pull/1389) (Dataspace Components) | ma3u/IdentityHub `fix/dcp-tck-1.3.0`, 1 commit | Sopra Steria | issue open; PR closed 20 Dec from my account, not merged, no review. 20 Dec comment on #1388: `main` still pins DCP TCK 1.2.2, the fix stays on the branch, #1389 can be reopened | wait for the maintainers |
| - | issue | [dcp-tck#257](https://github.com/eclipse-dataspacetck/dcp-tck/issues/257) (Dataspace TCK) | - | - | open, no answer | wait |
| - | issues | [platform-images#26](https://github.com/eclipse-cfm/platform-images/issues/26), [#27](https://github.com/eclipse-cfm/platform-images/issues/27) (Connector Fabric Manager) | - | - | open | 20 Dec comment on #26: `/api/check/health` answers on the EDC 1.0.0 release image; a rebuild on the 1.0.0 BOMs (with `wget`, as the image may lack `curl`) should fix it |
| - | issues | [cfm-dataspace#8](https://github.com/eclipse-cfm/cfm-dataspace/issues/8), [#9](https://github.com/eclipse-cfm/cfm-dataspace/issues/9) (Connector Fabric Manager) | ma3u/cfm-dataspace `fix/dispose-participant-context-id`, `fix/dispose-failure-keeps-vpas-in-error`, linked in my comments | private address | open since 7 Dec, no maintainer answer: dispose fails in every agent, and the Tenant Manager marks the VPAs `disposed` anyway (found in the CFM test, [docs/cfm-evaluation.md](docs/cfm-evaluation.md)) | re-author as Sopra Steria before a PR |
| - | discussion | [Connector#6341](https://github.com/eclipse-edc/Connector/discussions/6341) (Dataspace Components) | - | - | answered 9 Dec by Enrico Risa (wolf4ood), who opened #6345–#6347, all in 1.0.0; talk with the core team 14 Dec | done |
| 24 | PR | [tractusx-edc#3198](https://github.com/eclipse-tractusx/tractusx-edc/pull/3198) (Tractus-X) | `fix/token-interceptor-profile-name` | private address | closed 18 Dec, superseded by #3210 | none |

**Wave 1: all opened**

| # | Kind | Upstream | Branch in my fork or draft | Commits as | State, 25 Dec |
|---|---|---|---|---|---|
| 1 | PR | [tractusx-testlab#145](https://github.com/eclipse-tractusx/tractusx-testlab/pull/145) | `contrib/cx0126-part-type-cases`, 2 commits (changelog and AI note added 21 Dec) | Sopra Steria | opened 21 Dec: AI disclosed, IP review requested, licence of the example folder asked; 4 / 4 cases on EDC 1.0.0 |
| 3, 4, 5 | 3 PRs | industry-core-hub [#746](https://github.com/eclipse-tractusx/industry-core-hub/pull/746), [#747](https://github.com/eclipse-tractusx/industry-core-hub/pull/747), [#748](https://github.com/eclipse-tractusx/industry-core-hub/pull/748) | `contrib/dtr-empty-supplemental-semantic-ids`, `contrib/connector-require-https`, `contrib/backend-dependency-findings`, 1 commit each | Sopra Steria | opened 25 Dec on `main` (`5e59a98b`): AI disclosed, IP review requested; backend tests pass on each (638, 640, 637; 15 skipped, they need an S3 server). #748 overlaps with 7 Dependabot PRs, named in its text; its check `check-dependencies-backend` fails as on `main` (unverified packages, no push to forks) |
| 6, 7 | 2 issues | IdentityHub [#1393](https://github.com/eclipse-edc/IdentityHub/issues/1393), [#1394](https://github.com/eclipse-edc/IdentityHub/issues/1394) | drafts in [contrib/](contrib/README.md) | - | reproduced on 1.0.0 and posted on 25 Dec |
| 8 | issue | bpn-did-resolution-service [#576](https://github.com/eclipse-tractusx/bpn-did-resolution-service/issues/576) | draft in [contrib/](contrib/README.md) | - | reproduced on `main` (`3a18ab4`) and posted on 25 Dec, AI disclosed |
| 27 | issue | [tractusx-testlab#144](https://github.com/eclipse-tractusx/tractusx-testlab/issues/144), with the open Connector question inside | - | - | opened 21 Dec |

The red check "Test Report Summary" on #746–#748 is not about the code: the job can't write its comment on a PR from a
fork (403), and it fails on PRs from other forks too. The tests themselves are green.

**Wave 1, found when splitting item 19: opened 26 Dec**

| # | Kind | Upstream | Branch in my fork and text | Commits as | State, 26 Dec |
|---|---|---|---|---|---|
| 30 | PR | [industry-core-hub#749](https://github.com/eclipse-tractusx/industry-core-hub/pull/749) | `contrib/partner-already-exists-409`, [text](contrib/pr-ichub-partner-409.md) | Sopra Steria | 500 reproduced on `main` (`5e59a98b`) with Postgres, 409 with the fix; 639 backend tests pass |
| 31 | PR | [industry-core-hub#750](https://github.com/eclipse-tractusx/industry-core-hub/pull/750) | `contrib/catalog-part-not-found-404`, [text](contrib/pr-ichub-catalog-part-404.md) | Sopra Steria | 500 reproduced on `main` with Postgres, 404 with the fix; 639 backend tests pass |
| 32 | PR | [industry-core-hub#751](https://github.com/eclipse-tractusx/industry-core-hub/pull/751) | `contrib/frontend-healthcheck-ipv4`, [text](contrib/pr-ichub-frontend-healthcheck.md) | Sopra Steria | failing check reproduced in the base image with the `nginx.conf` of `main` |

**Needs the community's decision first (waves 2–4)**

| # | Kind | Upstream | Source | Commits as | Before it can go |
|---|---|---|---|---|---|
| 23 | discussion [#3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217), then PRs: the Tractus-X profile | tractusx-edc | [tractusx-profile/](tractusx-profile/) in this repository | private address | agree in the connector weekly; items 28 and 29; the profile files get Sopra Steria headers when they move upstream |
| 28 | test results, then PRs where the tests need a change | tractusx-edc `edc-tests` | 25 Dec: 50 of 58 control plane tests pass, by configuration alone | - | a decision on the check of the policy kind in contract definitions (an extension today); the transfer and EDR tests wait for the data plane (item 29) |
| 29 | the Tractus-X data plane on EDC 1.0 | tractusx-edc ([#2841](https://github.com/eclipse-tractusx/tractusx-edc/issues/2841), [#2863](https://github.com/eclipse-tractusx/tractusx-edc/issues/2863)) | none for the Tractus-X data plane | - | who does it, and in which steps |
| 17 | [comment on tractusx-sdk#247](https://github.com/eclipse-tractusx/tractusx-sdk/issues/247#issuecomment-8094566415) (posted 26 Dec), then PRs | tractusx-sdk | `sopra-steria/feat/edc-1.0-management-api-v4` (7 commits, on `main`), `sopra-steria/feat/edc-1.0-neptune-0.8.x` (8 commits, on `release/0.8.x`); local, not pushed | Sopra Steria (re-authored 20 Dec, headers added; tests 1078 and 888 passed) | the decision on wave 2 |
| 18 | PR | tractusx-testlab | `sopra-steria/feat/edc-1.0-management-api-v4` (3 commits on `main`, without the CX-0126 commit of item 1); local, not pushed | Sopra Steria (re-authored 20 Dec, headers and the AI note `AGENTS.md` asks for; unit tests 3143 passed) | after 17 |
| 19 | PR | industry-core-hub | `sopra-steria/feat/edc-1.0-local-stack` (7 commits, rebased on `main` 20 Dec); local, not pushed | Sopra Steria (re-authored 20 Dec, headers added; backend tests 664 passed) | after an SDK release. Split on 26 Dec: items 3–5 and 30–32 go on their own. The 500 when unsharing a twin is already fixed in [#719](https://github.com/eclipse-tractusx/industry-core-hub/pull/719), so that commit is no PR of mine; it also removes the partner's access in the registry, which #719 leaves to [#331](https://github.com/eclipse-tractusx/industry-core-hub/issues/331). What stays here: the SDK release and the MCP tool `get_connector_info` |
| 20–22 | collections, stack, CX-0127 cases | umbrella, starter kit, TestLab | the ma3u Bruno repos and this stack | private address; these repositories have no licence file yet | agree where they live; then re-author, license and add headers |
| - | test reference, not contributed | - | ma3u/tractusx-edc `edc-1.0.0`, 50 commits | both addresses | nothing: it stays a fork |

## The Tractus-X process I follow

Checked 20 Dec 2026 in sig-release, the Tractus-X docs and tractusx-edc. Where nothing is documented, this says so.

### Release timing

Tractus-X releases every quarter, named by date. Once a year a major release may contain critical breaking changes;
the other three are minor and backward compatible
([release process](https://eclipse-tractusx.github.io/docs/oss/release-process),
[sig-release](https://github.com/eclipse-tractusx/sig-release)). Which quarter is the major one is not written down.
The dates come from the [release planning board](https://github.com/orgs/eclipse-tractusx/projects/26/views/35):

| Release | Open Planning | Feature Freeze | Release |
|---|---|---|---|
| 27.03 | 11 Nov 2026, done | 4 Feb 2027 | 17 Mar 2027 |
| **27.06** | **24 Feb 2027** ([#1689](https://github.com/eclipse-tractusx/sig-release/issues/1689)) | 5 May 2027 | 16 Jun 2027 |
| 27.09 | 26 May 2027 | 5 Aug 2027 | 15 Sep 2027 |

Planning for 27.03 is closed, and Tractus-X EDC was not part of 26.12. **These dates are for orientation, not a target:**
Tractus-X EDC can release whenever something is ready, and a sig-release planning item is optional (Lars, 23 Dec).

### From agreement to release

1. **Agree on the steps in the contributor circle.** tractusx-edc asks for "no surprise PRs", so
   [discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217) and the Connector contributor
   weekly (Tuesday 13:00; Lars invited me to the ones from January 2027) come before any code. To agree: the thin image,
   the data plane, the review effort. The profile decision and the data plane belong in a decision record
   (`docs/development/decision-records` in tractusx-edc). Drafts, 25 Dec: the
   [briefing for the weekly](contrib/briefing-connector-weekly.md) and the
   [decision record](contrib/decision-record-edc-1.0.md).
2. **Run the end-to-end tests of Tractus-X EDC on the profile** (item 28) and bring the list of gaps to the weekly.
3. **The data plane on EDC 1.0** (item 29), before the switch.
4. **Switch to the profile and the thin image** (items 23, 25) once all end-to-end tests pass, the transfer, EDR and
   token refresh tests included.
5. **Release when it is ready,** with a "Breaking changes" section in the release notes
   ([TRG 1.03](https://eclipse-tractusx.github.io/docs/release/trg-1/trg-1-03)) and a migration guide for operators
   and users ([TRG 1.09](https://eclipse-tractusx.github.io/docs/release/trg-1/trg-1-09); tractusx-edc keeps its
   guides in `docs/migration`).

Optional: a feature in sig-release with the
[feature template](https://github.com/eclipse-tractusx/sig-release/blob/main/.github/ISSUE_TEMPLATE/1_feature_template.md),
if the maintainers want the migration on the release planning board.

### Breaking changes for members

What the migration changes for anyone running a Tractus-X EDC connector:

- the Tractus-X EDC control plane images give way to the upstream image, or to a thin Tractus-X image built from the
  upstream BOM, with the Tractus-X profile;
- Management API v3 is gone (v4, or v5 for multi-participant runtimes), and so is the EDR API under `/v3/edrs`;
- DSP 0.8 is gone ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)): partners that
  only speak DSP 0.8 can no longer talk to a 1.0 connector. Partners on Tractus-X EDC 0.13.0 can, over DSP 2025-1 (tested
  28 Dec, see [what the migrated side has to set up](tools/db-migration/README.md#partners-that-stay-on-tractus-x-edc-0130)):
  members can switch one by one, but each one gets a new DSP address its partners need;
- the Tractus-X data plane (public API v2, token refresh) lost its base in EDC 1.0. It has to be there before members
  switch (item 29); what changes for them depends on how it is built;
- policies become CEL expressions, the BPN groups a partner seed;
- the database schema changes, and EDC 1.0.0 has no upgrade in place. A
  [first script](tools/db-migration/README.md) (26 to 28 Dec) copies the data of Tractus-X EDC 0.13.0 into the new schema:
  assets, policies, contract definitions, agreements and partner groups arrive. Running transfers have to be started
  again, and agreements made over DSP 0.8 negotiated again. Tested with both sides migrated
  and with one side still on 0.13.0: copied policies decide correctly, and a new transfer on a copied agreement starts.
  Policies with several values need rewriting, which the script does.

Tractus-X has **no documented lead time** for announcing breaking changes in products today.
[sig-release#1781](https://github.com/eclipse-tractusx/sig-release/issues/1781) (breaking-change management) and
[#1782](https://github.com/eclipse-tractusx/sig-release/issues/1782) (change and deprecation notices) work on it, both
without a contributor yet. Until that lands, I propose this, modelled on the KIT deprecation process
([TRG 10.05](https://eclipse-tractusx.github.io/docs/release/trg-10/trg-10-05), a draft), which announces a deprecation
one release cycle ahead:

- announce the migration on [tractusx-dev](https://accounts.eclipse.org/mailing-list/tractusx-dev) as soon as the
  maintainers agree on the steps;
- keep Tractus-X EDC 0.x supported for at least one release after the first release on EDC 1.0, so members can
  upgrade partner by partner;
- ship the migration guide, the profile and the test suites in the same release;
- ask in #1781 how this fits the framework, and offer help there.

### Rules for every pull request

- **ECA and sign-off:** the ECA on the commit author's address covers the DCO; web sign-off is off. Done for the
  Sopra Steria address (audit above).
- **Headers:** `Copyright (c) <year> Contributors to the Eclipse Foundation` and the SPDX line
  ([TRG 7.02](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-02)), plus the Sopra Steria line.
- **Dependencies:** the `DEPENDENCIES` file stays current with the Eclipse Dash tool. A "rejected" library means the
  PR is rejected; a "restricted" one needs an IP ticket that only a committer can open
  ([TRG 7.04](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-04)).
- **IP review before the merge** ([TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03)): needed
  for a contribution of 1,000 lines or more, with cryptography, or not written 100% by Eclipse contributors (the TRG
  names copied and AI-generated code). A committer requests it from the Eclipse IP Team. Wave 1 is below 1,000 lines
  per PR (largest: TestLab, +636). The SDK dialect (+2,891), the profile (1,362 lines) and the Bruno collections
  (1,299 to 11,143 lines) are above it, so each needs an IP review: plan weeks, not days.
- **AI use is disclosed** (decided 20 Dec), as Eclipse EDC asks for: the `ai` label where a repository has one,
  otherwise a note in the PR. Each PR asks a committer to request the IP review under TRG 7.03. Done for #560 on 20 Dec.
- **Review:** the product team reviews the content, then a committer; only committers merge
  ([code reviews](https://eclipse-tractusx.github.io/docs/oss/code-reviews)). In tractusx-edc: focused PRs,
  Conventional Commits titles under 80 characters, reviews within two business days.

### Where to talk

- [tractusx-dev](https://accounts.eclipse.org/mailing-list/tractusx-dev): the official channel for announcements and
  decisions.
- Matrix on matrix.eclipse.org: `#tractusx-edc`, `#tractusx-release-planning`, `#automotive.tractusx`.
- [Community Office Hour](https://eclipse-tractusx.github.io/community/open-meetings), Fridays 10:05–11:00 Berlin
  time, with published minutes.
- The Connector contributor weekly, Tuesdays 13:00, by invitation from Lars Geyer-Blaumeiser.
- Eclipse EDC side: Enrico Risa ([wolf4ood](https://github.com/wolf4ood)), the single point of contact of the EDC core team (since the talk of 14 Dec).

## Evidence

**On the final EDC 1.0.0** (20 Dec, branch `edc-1.0.0`, connectors on PostgreSQL and HashiCorp Vault): `e2e.sh`
18 / 18, also after a restart of all three connectors; DCP TCK 1.3.0 and 1.2.2 against IdentityHub and IssuerService
95 / 95 each; DPS TCK 1.3.4 33 passed, 0 failed, 7 known siglet cases; the Tractus-X profile on the upstream image
`ghcr.io/eclipse-edc/controlplane:1.0.0` 45 / 45 policy cases and the gate 11 / 11 (12 / 12 after the profile changes of 20 Dec); TestLab `tck.sh` 4 / 4,
`cx0126.sh` all suites, `smoke.sh` 16 passed, 1 failed, 1 skipped (item 27); the ICHub journey 10 / 10 and its MCP
add-on; Bruno data exchange 41 / 41, Industry Core 330 / 330, onboarding 80 / 80. CI on 1.0.0:
[run #48](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/50835184767) (21 Dec), 544 passed, 0 failed, 9 skipped (item 27 among them), all green.

The full regression on the local stack (`edc-1.0-stack`, EDC 1.0.0-RC8, 4 Dec) is green, and the same suites run in CI on every push (run #10 on 4 Dec: 512 passed, 0 failed, 1 skipped):

| Suite | Result |
|---|---|
| E2E, offer to data and refusals (`e2e.sh`) | 18 / 18 |
| Tractus-X EDC E2E TCK via TestLab (`tck.sh`) | 4 / 4 |
| TestLab connector-dtr-smoke (`smoke.sh`) | 17 passed, 1 skipped |
| TestLab CX-0126 suites (`cx0126.sh`) | all suites pass |
| ICHub journey (`ichub-journey.sh`) | all checks pass |
| DCP TCK 1.2.2 against IdentityHub and IssuerService (`dcp-tck.sh`) | 19 / 19, 35 / 35, 41 / 41 |
| Bruno: data exchange | 18 requests, 41 / 41 tests |
| Bruno: Industry Core (CX-0126, CX-0127, partner, BOM as planned, serialized parts, negotiation step by step, registry API, Unique ID Push) | 148 requests, 330 / 330 tests (`bru run -r --env edc10-local --sandbox safe`, 4 Dec) |
| Bruno: onboarding and identity | 33 requests, 80 / 80 tests |

Details: [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md).

## Wave 1: works on today's releases, can go now

| # | Piece | Upstream target | Source in my forks | Type | Size |
|---|---|---|---|---|---|
| 1 | CX-0126 part type twin, PartTypeInformation and TC-17 (specific asset id visibility) | upstream Tractus-X: [eclipse-tractusx/tractusx-testlab](https://github.com/eclipse-tractusx/tractusx-testlab) | ma3u/tractusx-testlab `b2d74f2` | PR | 3 cases, +605 |
| 2 | BDRS accepts VCDM 2.0 presentations (JOSE) and reads VCDM 2.0 bitstring status lists | upstream Tractus-X: [eclipse-tractusx/bpn-did-resolution-service](https://github.com/eclipse-tractusx/bpn-did-resolution-service) | ma3u/bpn-did-resolution-service `feat/vcdm2-presentations` (2 commits) | PR [#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560), open | +331 |
| 3 | ICHub: the registry returns `supplementalSemanticIds: []` but rejects it on write, so re-sharing a twin fails | upstream Tractus-X: [eclipse-tractusx/industry-core-hub](https://github.com/eclipse-tractusx/industry-core-hub) | part of `52cd1061` | bug-fix PR | small |
| 4 | ICHub: `provider.connector.require_https` switch (default `true`) for local http stacks | industry-core-hub | part of `52cd1061` | PR | small |
| 5 | ICHub: HIGH dependency findings (anyio, certifi, cryptography, urllib3, …; remove the unused python-jose and ecdsa) | industry-core-hub | `52cd1061`, `1ceccd8b` without the SDK branch pin | PR | small |
| 6 | Finding: if a required claim is missing, the IssuerService retries the mapping up to 80 times (about six hours) before it rejects the request; reproduced on EDC 1.0.0 on 25 Dec | upstream Eclipse EDC: [eclipse-edc/IdentityHub](https://github.com/eclipse-edc/IdentityHub) | onboarding collection, folder 03 | issue | - |
| 7 | Finding: the issuer admin API can't read, patch or delete a holder whose id contains `%3A` (400/404); reproduced on EDC 1.0.0 on 25 Dec | upstream Eclipse EDC: eclipse-edc/IdentityHub | onboarding collection | issue | - |
| 8 | Finding: the BDRS management API stores a malformed BPN (204) | upstream Tractus-X: bpn-did-resolution-service | onboarding collection, folder 03 | issue | - |
| 27 | Finding: on EDC 1.0.0 with SQL stores a participant can't negotiate with itself. `edc_contract_agreement` is `UNIQUE (agr_agreement_id, agr_participant_context_id)`, so in a negotiation inside one participant context the consumer side can't store the agreement the provider side already stored (duplicate key, 400, the provider terminates); the in-memory store allows it. TestLab's `dataplane-callback` smoke test does exactly that (engine connector to its own DSP endpoint). Since 21 Dec `smoke.sh` skips it as a known finding, so the stack's CI shows the rest; `KNOWN= ./smoke.sh` runs it | tractusx-testlab (a partner connector in the infrastructure); the open question for Eclipse EDC: Connector (memory and SQL store disagree) goes into the issue | `smoke.sh` on the stack, 20 Dec | issue, target to decide | - |
| 30 | ICHub: registering a BPNL twice answers 500 instead of 409 | industry-core-hub | `contrib/partner-already-exists-409` | PR [#749](https://github.com/eclipse-tractusx/industry-core-hub/pull/749), open | +46 |
| 31 | ICHub: reading a catalog part that does not exist answers 500 instead of 404 | industry-core-hub | `contrib/catalog-part-not-found-404` | PR [#750](https://github.com/eclipse-tractusx/industry-core-hub/pull/750), open | +66 |
| 32 | ICHub: the frontend container is reported unhealthy because the health check uses IPv6 | industry-core-hub | `contrib/frontend-healthcheck-ipv4` | PR [#751](https://github.com/eclipse-tractusx/industry-core-hub/pull/751), open | 1 line |

Notes:

- **Item 1** passes against the 0.12.3 umbrella and against EDC 1.0. It doesn't depend on the SDK work.
- **Item 2** is backward compatible: the presentation format follows the data model version. Without it, no EDC 1.0 participant can use BDRS. That makes it the first building block of the migration.
- **Items 3–5** come out of one local commit and are split by topic for review.
- **Items 6–8:** search for duplicates first. Each issue needs the exact versions (items 6 and 7: reproduced on IdentityHub and IssuerService 1.0.0 on 25 Dec, no duplicates found; item 8: reproduced on unmodified BDRS `main`, `3a18ab4`, on 25 Dec, no duplicates found), steps to reproduce from the Bruno requests, the expected and the actual result.

## Wave 2: the EDC 1.0 migration as the Tractus-X profile (agree first)

**Timing:** Eclipse EDC 1.0.0 was released on 18 Dec 2026. The profile runs on the upstream release image
`ghcr.io/eclipse-edc/controlplane:1.0.0`. My Tractus-X EDC fork moved to EDC 1.0.0 on branch `edc-1.0.0` and
stays the reference the profile is tested against. Nothing from the release candidates goes upstream. What is verified on 1.0.0 and what is still open:
[issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2).

**The maintainers' roadmap** (Lars Geyer-Blaumeiser, EDC workshop at the Community Days and mail of 7 Dec), and where
my work fits:

| # | Maintainers' step | My pieces |
|---|---|---|
| 1 | Update to upstream 1.0.0 without loss of functionality: (a) backport the data plane and reimplement it on the DPS API; (b) Management API v3 backport or straight to v4/v5; (c) drop DSP 0.8 ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)); (d) check the extensions against upstream changes | (d): what breaks, found by porting my fork ([ANALYSIS.md](https://github.com/ma3u/tractusx-edc/blob/edc-1.0.0/docs/edc-1.0-migration/ANALYSIS.md)). (b): the SDK dialect targets v4 (items 17, 18); the profile's participant serves v5. (c): the profile speaks DSP 2025-1 only, as #2840 wants. (a): **the prerequisite for the switch** (item 29). Not built yet; I offer my experience with DPS, see below. |
| 2 | Adopt upstream mechanisms: downstream functionality as CEL snippets; upstream features such as the BPNL from the stored credentials | The profile and its CEL policy set (item 23), 45 / 45 policy cases |
| 3 | Decide the runtime strategy: the upstream single runtime, or an own runtime with the features the X-initiatives need (e.g. connector discovery) | My proposal: the upstream control plane with the Tractus-X profile, and a thin Tractus-X image (upstream BOM plus extensions) for what the X-initiatives need, e.g. connector discovery (item 25) |
| 4 | Design a data plane without the gateway/proxy ("secret door"); the upstream siglet approach will most likely not fit IT infrastructures with standard IP policies | Not solved by me. My fork uses siglet and a small proxy only to keep the stack testable. I offer the test suites and my findings for the design; the design itself is the maintainers' lead. |

Without the data plane there is no solution that is relevant for Catena-X (Lars, 7 and 23 Dec). So step 1(a) comes before
the switch to the profile. The profile and the test suites are groundwork for steps 2 and 3, and the fork's findings for
step 1(d), not a finished migration.

- **State of upstream Tractus-X EDC** (checked 20 Dec in `gradle/libs.versions.toml` of each tag): Tractus-X EDC
  0.12.0–0.12.4 build on Eclipse EDC 0.15.1 (0.12.4, 18 Dec: a security fix), Tractus-X EDC 0.13.0 (27 Aug) on
  Eclipse EDC 0.17.0, and main (Tractus-X EDC 0.14.0-SNAPSHOT) on Eclipse EDC 0.18.2 since 1 Dec
  ([#2933](https://github.com/eclipse-tractusx/tractusx-edc/issues/2933)). No issue for EDC 1.0 exists yet.
- **Related:** [#2839](https://github.com/eclipse-tractusx/tractusx-edc/issues/2839), "Adapt test cases to use
  management api v4", was closed on 18 Dec by [#3209](https://github.com/eclipse-tractusx/tractusx-edc/pull/3209).
- **Step 1, opened 20 Dec as [tractusx-edc discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217)**
  (Connector Special Interest Group): a discussion in upstream Tractus-X EDC, "Migration to Eclipse EDC 1.0", that proposes the
  Tractus-X profile on the upstream images instead of a Tractus-X EDC release (item 23), with the profile and this
  stack as references. Next: the connector weekly in January 2027 (see
  [From agreement to release](#from-agreement-to-release)).
  - The evidence of what breaks is my Tractus-X EDC fork on EDC 1.0.0,
    [ma3u/tractusx-edc `edc-1.0.0`](https://github.com/ma3u/tractusx-edc/tree/edc-1.0.0): 50 commits, 292 files,
    +7727 / −3170. It has passed the suites above.
  - Ask for the owner, the repository that carries the profile, and where what still needs code goes.
- **The data plane is the prerequisite (item 29).** Upstream Eclipse EDC 1.0 removed the data-plane framework,
  `data-plane-spi` and the legacy signalling; only DPS 1.0 remains. The Tractus-X data plane, its proxy, public API v2 and
  token refresh have no base left.
  - **The maintainers' route,** as I read their issues: take over the data plane code into Tractus-X and clean it up
    ([#2841](https://github.com/eclipse-tractusx/tractusx-edc/issues/2841)), then replace the signalling, with the new API
    as a controller layer ([#2863](https://github.com/eclipse-tractusx/tractusx-edc/issues/2863)). Both are open and
    unassigned (24 Dec). To confirm in the weekly.
  - This route is not among the options in my
    [ANALYSIS.md](https://github.com/ma3u/tractusx-edc/blob/edc-1.0.0/docs/edc-1.0-migration/ANALYSIS.md): A builds a new
    data plane on the Dataplane Core SDK, B keeps the old signalling.
  - **What I have:** siglet and a small proxy that sets `Edc-Bpn`, only to keep the stack testable, and an Azure Storage
    data plane on the Dataplane Core SDK, running against EDC 1.0.0
    ([docs/azure-dataplane-on-edc10.md](docs/azure-dataplane-on-edc10.md)). Neither replaces the Tractus-X data plane.
- **The end-to-end tests are the acceptance criterion (item 28).** The profile passes my own gate and policy cases, and my
  fork the four TestLab cases in `tck/e2e`. The Java tests in `edc-tests/e2e` ran against the profile for the first time on 24 Dec ([results](tractusx-profile/e2e/RESULTS.md)).
  - They start control plane and data plane in one runtime
    ([#2762](https://github.com/eclipse-tractusx/tractusx-edc/issues/2762)), so they need a setup against an image first.
  - First the catalog, policy and negotiation tests; the transfer, EDR and token refresh tests need item 29.

### Acceptance criterion: the end-to-end tests of Tractus-X EDC

The migration is accepted when the end-to-end tests of upstream Tractus-X EDC (`edc-tests/e2e`) pass on the Tractus-X
profile, with the Tractus-X data plane on EDC 1.0.

- My own gate (14 / 14), the policy cases (45 / 45) and the TestLab suites are supporting evidence. They don't replace
  these tests.
- A test that can't pass because EDC 1.0 dropped the feature (e.g. DSP 0.8, Management API v3) is adapted or removed only
  with the maintainers' agreement, and listed with the reason.
- **State, 25 Dec: not met.** 50 of 58 control plane tests pass ([results](tractusx-profile/e2e/RESULTS.md), item 28), 53 with
  the thin image (item 25), and the data plane is missing (item 29).

### The approach: the Tractus-X profile

Tractus-X maintains no control plane code of its own on EDC 1.0. Two cases, and the profile is the same in both:

- **No extension needed:** the unmodified upstream image plus the Tractus-X profile. This runs in the stack.
- **Extensions needed:** a thin Tractus-X image, the upstream BOM plus these extensions, with the same profile (item 25).

Which case is the default depends on which extensions Catena-X requires: a question to the maintainers. The
recommendation came from the Eclipse EDC core team: confirmed in
[#6341](https://github.com/eclipse-edc/Connector/discussions/6341) on 9 Dec and in the talk of 14 Dec (contact: Enrico
Risa).

- Dataspace settings are configuration: profile, vocabulary, trusted issuer, DCP scopes, cached JSON-LD contexts.
- Policies are CEL expressions. Upstream loads them from configuration since 1.0.0
  ([#6345](https://github.com/eclipse-edc/Connector/issues/6345)); partners and partner groups stay a seed per participant.
- What still needs code (presentation cache, connector discovery, DID self-registration) goes into the thin Tractus-X
  image built from the upstream BOM (item 25). That is the route the EDC core team named: upstream plans no
  presentation cache and no custom DID lookup, and CFM can still deploy such an image.
- With the profile, most of the policy and DCP code of Tractus-X EDC becomes profile data. Which repository carries
  the profile is the maintainers' decision.
- In this stack: participant `plain` on the upstream release image `ghcr.io/eclipse-edc/controlplane:1.0.0`, with
  the profile named `tractusx` and the CEL expressions loaded from configuration: 45 / 45 policy cases, gate 14 / 14
  (25 Dec). Source: [tractusx-profile/](tractusx-profile/README.md).

| # | Piece | Upstream target | Source in my forks | Type | State |
|---|---|---|---|---|---|
| 23 | The Tractus-X profile: `profile.env`, the CEL policy set as configuration (28 left operands), the partner seed | upstream Tractus-X: tractusx-edc, or a repository of its own | [tractusx-profile/](tractusx-profile/) | proposal in discussion #3217 | runs in this stack; the switch needs items 28 and 29 |
| 24 | The token interceptor tells DSP 0.8 by the message, not by `/2025-1` in the URL, so any profile name works | tractusx-edc | ma3u/tractusx-edc `edc-1.0` (`63d0b64a`), on upstream `main` as `fix/token-interceptor-profile-name` | PR [#3198](https://github.com/eclipse-tractusx/tractusx-edc/pull/3198), closed | superseded by [#3210](https://github.com/eclipse-tractusx/tractusx-edc/pull/3210) and the DSP 0.8 removal ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)); keep only in the fork |
| 25 | The thin Tractus-X image, built from the upstream BOM with what stays code: presentation cache, connector discovery, DID self-registration | tractusx-edc | [tractusx-image/](tractusx-image/README.md), a local proof of concept | proposal, after 23 | 25 Dec: the upstream image plus one extension (policy kind in contract definitions), 53 of 58 control plane tests. The other three are not in it: the maintainers decide what Catena-X needs. The route the EDC core team named (#6341) |
| 26 | `/v5/celexpressions/test` accepts any right operand, not only a string ([#6346](https://github.com/eclipse-edc/Connector/issues/6346)) | upstream Eclipse EDC: Connector | - | - | fixed upstream in 1.0.0; `seed.py test` sends lists as lists |
| 28 | The end-to-end tests of Tractus-X EDC (`edc-tests/e2e`) against the profile: the acceptance criterion | tractusx-edc | - | results first, then PRs | 25 Dec: 50 of 58 control plane tests pass (29 in the first run); the policy rules of Tractus-X EDC run as JSON schemas in the profile. Left: 3 tests need code (policy kind in contract definitions; they pass with the thin image, item 25: 53 of 58), 3 pass with settings not in the profile yet, 2 compare error texts |
| 29 | The Tractus-X data plane on EDC 1.0: take over the code (#2841), then DPS as a controller layer (#2863). The prerequisite for the switch | tractusx-edc | none; experience from the Azure data plane in this stack | to agree | not started; who does it is open. Size: 16 data plane modules of EDC 0.18.2 have no 1.0.0 version, 120 files, about 10,000 lines ([briefing](contrib/briefing-connector-weekly.md#the-data-plane-in-numbers)) |

Follow-ups in the profile once upstream lands its part:

- [#6347](https://github.com/eclipse-edc/Connector/issues/6347) is in 1.0.0: set operators bind the right operand as a
  list. A comma separated string stays one element, so the CEL expressions keep the split and apply it to every element
  (done 20 Dec; 3 of the 45 cases failed before).
- Done 20 Dec: the CEL expressions load from configuration
  ([#6345](https://github.com/eclipse-edc/Connector/issues/6345)); the profile is named `tractusx` (item 24 is in my
  fork); the redundant global `edc.iam.trustedissuer.cx.id` is gone. Gate 12 / 12, `e2e.sh` 18 / 18.
  (`edc.dsp.callback.virtual` replaces `web.http.protocol.virtual`: done earlier.)

## Wave 3: depends on wave 2

| # | Piece | Upstream target | Source in my forks | Type |
|---|---|---|---|---|
| 17 | SDK dialect for EDC 1.0 Management API v4 (working name `neptune`): policies the way v4 validates them, retire/unretire, push destination in `dataplaneMetadata`; plus a variant for the 0.8 line | upstream Tractus-X: [eclipse-tractusx/tractusx-sdk](https://github.com/eclipse-tractusx/tractusx-sdk) | ma3u/tractusx-sdk `sopra-steria/feat/edc-1.0-management-api-v4` (7 commits), `sopra-steria/feat/edc-1.0-neptune-0.8.x` | the issue exists: [#247](https://github.com/eclipse-tractusx/tractusx-sdk/issues/247) (name `neptune`, for Tractus-X EDC 0.13.0). [Comment on the scope](https://github.com/eclipse-tractusx/tractusx-sdk/issues/247#issuecomment-8094566415) posted 26 Dec ([text](contrib/comment-sdk-247-neptune.md)), then PRs. Tested 26 Dec: assets, policies and contract definitions work on Tractus-X EDC 0.13.0 and `main` over `/v4`; EDR, discovery and retirement exist there only on `/v3` |
| 18 | TestLab binds EDC 1.0 connectors through the new dialect; agreement retirement over v4 | tractusx-testlab | `sopra-steria/feat/edc-1.0-management-api-v4` (3 commits) | PR after 17 |
| 19 | ICHub on the SDK release with the new dialect (drop the branch pin) | industry-core-hub | `sopra-steria/feat/edc-1.0-local-stack` (7 commits) | PR after an SDK release |

## Wave 4: collections and the local stack (agree where they live)

| # | Piece | Candidate home in upstream Tractus-X | Question to settle |
|---|---|---|---|
| 20 | Bruno collections: data exchange, Industry Core, onboarding and identity | [tractus-x-umbrella `docs/common/api/bruno`](https://github.com/eclipse-tractusx/tractus-x-umbrella/tree/main/docs/common/api/bruno) (has the data-exchange and IdentityHub collections today); ICHub `docs/api/bruno`; or tutorial-resources | My collections are Bruno 3 OpenCollection YAML, generated by `tools/generate.py`. The umbrella uses classic `.bru` files. Which format and which repo? Collections for EDC 1.0 fit only once the umbrella ships EDC 1.0. Until then, keep them in the ma3u repos and link them from the docs. |
| 21 | Docker Compose stack for EDC 1.0 with IdentityHub, IssuerService, BDRS, DTR, ICHub and the test scripts | [tractusx-starter-kit](https://github.com/eclipse-tractusx/tractusx-starter-kit) (Docker Compose, v0.0.1) | Is an "EDC 1.0 preview" profile welcome there, or does it stay a standalone repo? |
| 22 | CX-0127 (serialized parts, BOM as built, usage as built) and CX-0126 BOM-as-planned checks as TestLab cases | tractusx-testlab | Today they exist only as Bruno tests. Port them to the TCK format once item 1 is merged. |

## Not ready yet

- PCF, CCM and Ecopass through ICHub.
- Serialized parts through ICHub.
- BDRS against a 0.12.3 participant.

## Open questions for the maintainers

Asked at the Community Days and now in
[tractusx-edc discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217):

1. The profile: "sounds reasonable" in general (Lars, 23 Dec). Open: which repository carries it (item 23), and which of
   presentation cache, connector discovery and DID self-registration does Catena-X require, so that the thin image is
   needed from the start (item 25)?
2. The data plane (item 29): is #2841, then #2863 still the plan, who works on it, and where can I help?
3. Do the migration guide and 0.x support for one more release fit?
4. Reviewers for tractusx-edc, the SDK and TestLab; Stephan Bauer as reviewer for the Industry Core tests?
5. Where the Bruno collections live, and in which format (item 20)?
6. Is the SDK dialect name and version line OK (item 17)?
7. Is an EDC 1.0 profile welcome in the starter kit (item 21)?

The branches and texts for wave 1 are ready in [contrib/](contrib/README.md). Order: 2 (BDRS, open as #560), 1
(TestLab), 6–8 (issues), 3–5 (ICHub). Then wave 2, in the order of
[From agreement to release](#from-agreement-to-release).
