# Security policy

Campus Motion handles health data (weight, height, birth date) and other personal data of students and staff at EPFL and UNIL. A vulnerability that exposes it is the most serious kind of problem this project can have, so please report it privately and give us time to fix it.

## Supported versions

Only the latest release and the `main` branch receive security fixes. Until the first public release is tagged, only `main` is supported.

## Reporting a vulnerability

Do not open a public issue, pull request or discussion for a vulnerability, and do not post details in a chat.

1. Open the repository on GitHub, go to **Security**, and choose **Report a vulnerability** (private vulnerability reporting).
2. Describe the problem, how to reproduce it, the platform and app version, and what an attacker could do.
3. Say whether health data, another member's data, credentials or tokens are involved. Please do not include real personal data in the report.

If the **Report a vulnerability** button is not available, ask an owner of the Campus-Motion organization on GitHub for a private channel (the owners are listed on the organization's **People** page). Do not describe the vulnerability in that first message.

## What to expect

- We acknowledge a report within 5 working days.
- We confirm whether we can reproduce it, and tell you how we rate its severity.
- We fix it on a private branch where possible, release the fix, and then credit you in the changelog if you want to be named.
- Problems involving health data or another member's data are treated as the highest severity.

## Scope

In scope: the Flutter app in this repository for Android, iOS and the web, including its handling of tokens, credentials, health data and data export or deletion.

Report these elsewhere:

- **Backend or API problems** go to the backend repository (`Campus-Motion/Back_End_App`) through the same private process.
- **Problems in a third-party package** should be reported to that package first; tell us if it affects this app.

Lower priority, because they cannot affect a release build:

- Behaviour that only exists in debug builds or in the offline demo (`--dart-define=MOCK_API=true`).

A problem that needs physical access to an unlocked device is still in scope. It is rated by what it exposes, so one that exposes health data or another member's data is the highest severity.
