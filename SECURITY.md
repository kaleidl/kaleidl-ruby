# Security policy

## Supported versions

| Version | Supported |
| --- | --- |
| 0.1.12 (latest release) | yes |
| anything older | no |

## Reporting a vulnerability

This repository has no reporting form of its own yet. Report privately
through GitHub private vulnerability reporting on the fleet's core
repository: open a security advisory at
https://github.com/kaleidl/kaleidl-rs/security/advisories/new and name
this repository in the title. Please do not open a public issue.

## Scope

Kaleidl is a labeling engine: it reads a profile (LML or YAML) and a
document tree and computes label strings. It opens no ports and makes no
outbound requests, so there is no network surface; the surface is the code
that parses profile and document files.

In scope: a crafted profile or document that crashes, hangs, exhausts
memory or reads outside the given files, in the magnus extension, in the
core it wraps, or in the loader that resolves the profile path a host
hands it. Out of scope: a host application that passes untrusted input
somewhere else, and anything that needs access to the machine the gem
runs on.
