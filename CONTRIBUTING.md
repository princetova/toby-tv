# Contributing to TOBY TV

TOBY TV is intended to be understandable and maintainable by another developer or team. Contributions should therefore be focused, reviewable, tested, and documented.

## Feature branches

Create a short-lived branch from the current approved base branch for each change. Use a descriptive name such as:

- `feat/account-registration`
- `fix/playback-expiry`
- `docs/video-pipeline`
- `chore/ci-foundation`

Keep a branch limited to one coherent purpose. Synchronize with the base branch before requesting final review and avoid mixing unrelated formatting or refactoring into a feature change.

## Pull requests

All changes should be proposed through a pull request. A pull request should:

- explain the problem and the chosen solution;
- identify affected systems and modules;
- link the relevant issue, design, contract, or ADR;
- describe validation performed and any known limitations;
- include screenshots or recordings when user-interface behavior changes;
- update documentation and tests alongside the implementation; and
- remain small enough to review safely whenever practical.

At least one authorized reviewer should approve a pull request before it is merged. Changes must not be merged while required checks are failing.

## Conventional commits

Use Conventional Commit messages so history communicates intent consistently:

```text
<type>(optional-scope): concise description
```

Common types include `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, and `chore`.

Examples:

```text
docs(architecture): record modular monolith decision
feat(auth): add account verification endpoint
fix(player): stop playback after entitlement expiry
```

Do not include passwords, tokens, personal data, licensed media, or other secrets in commit messages or repository history.

## Tests and documentation

Every implemented feature must include tests appropriate to its risk and layer. Bug fixes should include a regression test where feasible. All applicable checks must pass before merge.

Documentation is part of the feature. Update setup guidance, API contracts, database notes, security considerations, architecture records, and user-facing behavior whenever a change makes them inaccurate.

## Architectural changes

Large architectural changes require approval before implementation. Propose an ADR describing the context, decision, alternatives, consequences, migration impact, and review conditions. Do not begin a cross-system redesign until the ADR has been reviewed and accepted by the project owner or designated architecture reviewers.

## Legal content requirement

Do not add, upload, reference, or publish media unless its use has been explicitly authorized and the required evidence is available to the approved content workflow.
