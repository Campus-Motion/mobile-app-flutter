# Changelog

All notable changes to Campus Motion are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## How entries are added

Maintainers write the entries when they cut a release, from the titles of the pull requests merged since the last tag. The Conventional Commit type in the title decides the group:

| Title type | Group |
|---|---|
| `feat` | Added |
| `fix` | Fixed |
| `refactor`, `chore` | Changed |
| a title that removes a feature or file | Removed |
| a fix for a vulnerability | Security |

`docs` and `test` pull requests are left out unless they change what users or contributors must do. Each entry is one line in plain words and ends with the pull request number. Dates use the ISO 8601 form, `YYYY-MM-DD`.

## [Unreleased]

No release has been published yet. The first tag will be `v1.0.0`.

### Changed

- Android no longer backs up or transfers the app's local data (#139).
- Demo mode now ends cleanly: logging out, signing in or signing up after a demo session reaches the real service, and the demo token is never stored (#137).

### Fixed

- `setState` is no longer called after a screen is closed in Settings, Edit Profile and Social (#141).
- Demo mode is shown only in debug builds and in builds launched with `MOCK_API=true` (#134).

### Removed

- Controls that did nothing: "Continue with Google", "Forgot Password?", "Connect Devices" and "Change Email/Password" (#138).
- The invented statistics and the placeholder start button on the Connected Trail tab (#142).
- Unused template images and the unused `flutter_signin_button` package (#140).
