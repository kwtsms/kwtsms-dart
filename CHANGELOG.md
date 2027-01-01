# Changelog

## [Unreleased]

### Changed
- A Kuwait number without 965 gets a clear message: add 965 in front.

## [0.6.0] - 2027-01-01

### Changed
- One API call takes up to 500 numbers, before 200. A longer list is split into groups of 500.
- The list of error codes matches the API documentation: ERR005 and ERR034 are gone.

### Fixed
- Bug fixes.
## [0.5.0] - 2026-12-30

### Changed
- The same `clientRef` with other numbers, message, sender ID or test flag now returns `REFERENCE_REUSED` and sends nothing. Before, it returned the first result and the new message was not sent.
- A send to more than 200 numbers with a `clientRef` returns an error and sends nothing. Before, the reference was ignored.
- A send to more than 200 numbers where no batch was accepted and at least one has no answer now returns `UNKNOWN_OUTCOME` as its code.
- A send answered with a kwtSMS error code and HTTP 5xx now returns that code, not `UNKNOWN_OUTCOME`, and the `clientRef` can be used again.
- A send no longer follows a redirect, so a message is never posted twice. A redirect or an empty result returns `UNKNOWN_OUTCOME`.
- Message cleaning keeps text such as "1 < 2", and phone numbers with digits other than 0-9, Arabic or Persian are refused.

### Fixed
- Bug fixes.

## [0.4.1] - 2026-12-24

### Changed
- The client writes a log file only when you give it a path. If you want a log, use a full path outside any web folder. A path that you already set in `KWTSMS_LOG_FILE` stays in use. Delete any `kwtsms.log` that an older version left in your project folder.

## [0.4.0] - 2026-12-20

### Added
- Unknown outcome: a send that may have reached kwtSMS without an answer returns UNKNOWN_OUTCOME and is never retried automatically.
- Optional client_ref: a repeated send with the same reference is not sent twice.
- Error code ERR037 (HTTPS required).

### Fixed
- Bug fixes.
- KWTSMS_TEST_MODE accepts 1, true, yes or on, in any case, like the other kwtSMS libraries.

## [0.3.0] - 2026-12-09

### Added
- Error codes ERR034, ERR035, ERR036.

### Changed
- Credit values keep decimals: `pointsCharged` is `num` (use `.toInt()` where an `int` is needed).
- Credit values use the exact decimal values when the API sends them.

### Fixed
- Bug fixes.

## [0.2.0] - 2026-11-07

### Added
- Client identifies itself with name and version; optional app name argument.

### Changed
- Package author and license holder are now kwtSMS.

## [0.1.12] - 2026-03-13

### Added
- Country-specific phone validation.
- Trunk prefix handling in phone normalization.
- Secrets scan workflow.

### Changed
- `validatePhoneInput()` uses country-specific rules.

## [0.1.11] - 2026-03-13

### Removed
- Built-in CLI. Use [kwtsms-cli](https://github.com/kwtsms/kwtsms-cli) instead.

## [0.1.10] - 2026-03-07

### Added
- Auto-created GitHub Releases from tags.
- Dependabot tracking for Dart pub dependencies.

## [0.1.9] - 2026-03-07

### Added
- Raw API example.
- Bulk send integration test.
- Export `apiRequest` for direct API access.
- New README sections and links.

### Changed
- README rewritten to the kwtSMS client library standard.

## [0.1.8] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.7] - 2026-03-06

### Added
- Examples section in README.

## [0.1.6] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.5] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.4] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.3] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.2] - 2026-03-06

### Fixed
- Bug fixes.

## [0.1.1] - 2026-03-06

### Fixed
- Bug fixes.
- Automated pub.dev publishing.

## [0.1.0] - 2026-03-06

### Added
- Initial release
- KwtSMS client with all API endpoints
- Bulk send with automatic batching
- Phone number normalization and validation
- Message cleaning
- .env file loading
- JSONL logging
- CLI tool (kwtsms command)
- Error code mapping with developer-friendly messages
- Test mode support
