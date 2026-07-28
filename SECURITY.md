# Security Policy

Security is a design requirement for TOBY TV. This planning document records expectations for future implementation; it does not claim that the described controls already exist.

## Secrets and sensitive data

Passwords, API tokens, private keys, signing material, production connection strings, and other secrets must never be committed to the repository. Use approved secret-management and environment-configuration mechanisms when they are introduced. `.env.example` must contain variable names with empty or clearly fake values only.

If a secret is accidentally exposed, treat it as compromised: notify the responsible maintainer, revoke or rotate it, assess repository history and logs, and document the incident according to the future response process.

## Responsible reporting

Do not disclose suspected vulnerabilities publicly or in a public issue. Report them privately to the project owner or the designated security contact. A dedicated reporting address and response targets will be added before a public or production release.

A useful report should include the affected area, reproducible steps, likely impact, relevant versions, and any safe supporting evidence. Do not access other users' data, disrupt services, or retain sensitive information while investigating.

## Planned security areas

Future implementation and review must cover:

- secure user authentication, session management, credential storage, verification, recovery, and abuse controls;
- short-lived, signed playback access enforced by trusted backend and delivery systems;
- validation and safe handling of all untrusted input at system boundaries;
- least-privilege administrator access, stronger administrator authentication, separation of duties, and auditable actions;
- dependency, source, secret, and infrastructure scanning in the development and release process;
- encryption in transit and appropriate protection of sensitive data at rest;
- rate limiting, logging, monitoring, alerting, incident response, backup, and recovery; and
- privacy-conscious collection, retention, and deletion of account and viewing data.

Detailed threat models and control designs will be maintained in [`docs/security/`](docs/security/) before the relevant production features are released.
