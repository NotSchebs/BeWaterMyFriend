# The kip project

SipSensei was built for the Mini-Challenge *KI-gestütztes Programmieren* (kip, AI-assisted programming), HS26, by Sébastien André Bagdasarianz. The task was to build an app together with an AI and report what we found.

## How we worked

- I designed the app, its data model and its calculation logic. Claude (Anthropic) implemented most of the code with me, which is why many commits list Claude as a co-author.
- Core logic is test-driven: day boundary, totals, goal calculation, Health plan and more live in `SipSensei/Logic` as pure, tested code. The UI is checked by hand and with smoke tests on a real iPhone.
- Every step is recorded in the development diary, with what was done, the decision and whether it worked.

## The name

The app was first called BeWaterMyFriend. That phrase is linked to Bruce Lee and filed as a trademark, so the app was renamed SipSensei on 5 Nov 2026. The project, targets, folders and types use the new name; only identifiers that existing installs depend on (bundle ID, App Group, Health metadata key, widget kind, link scheme) keep the old one, and so does this repository's name.

## After the course

It turned out well, so I plan to keep developing the app after the hand-in (29 Nov 2026).
