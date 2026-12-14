# Security policy

## Supported versions

Kade is pre-1.0. Only the `main` branch receives fixes.

## Reporting a vulnerability

Do not open a public issue. Report it privately through GitHub's private vulnerability reporting: [open a private report](https://github.com/VallejoM/kade/security/advisories/new).

Include what is affected, how to reproduce it, and the impact you expect. Kade is maintained by one person in their spare time: expect an acknowledgement within seven days and a fix or mitigation plan as soon as reasonably possible.

## Scope

In scope: the code, configuration and documentation in this repository, including the default configuration of the components Kade deploys.

Out of scope: vulnerabilities in upstream projects (report them to those projects; Kade will update its pins), and attacks that require administrative access to the cluster or cloud account.

## How Kade is secured

See the threat model and controls in [docs/security.md](docs/security.md).
