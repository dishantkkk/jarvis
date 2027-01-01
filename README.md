# Jarvis

A personal assistant for iPhone that runs on Apple's on-device model. Talk or type, and it checks your calendar, reminders and email, then answers out loud.

Less Iron Man, more "you have a meeting in ten minutes".

**Status:** early version, and a work in progress. Built for my own phone first.

## What it can do

- **Morning briefing:** today's calendar, open reminders, the weather and unread Gmail in one short answer
- **Email:** summarise unread mail, search Gmail, and draft a reply for you to review
- **Calendar and reminders:** read them, add to them, and tick reminders off
- **Timers and alarms:** as normal notifications, so they don't replace the Clock app
- **Notes and facts:** saved inside Jarvis on your phone
- **Contacts, driving time and weather**
- **Documents:** import a PDF or text file and ask about it
- **Voice:** speak to it, or start it with Siri ("Ask Jarvis")

## It asks before it acts

Jarvis never changes your calendar, reminders or notes on its own. It shows a card with what it wants to do, and nothing happens until you confirm. It can draft an email, but it can't send one.

## Privacy

- Answers come from Apple's on-device model. There is no server of mine.
- Gmail access is read-only, and the sign-in token is kept in the iOS Keychain.
- Chats and notes stay on the phone.
- It goes online for Gmail, for weather from [Open-Meteo](https://open-meteo.com), and for Apple's maps when you ask for driving time. Speech is recognised on the device where iOS supports it, and by Apple otherwise.

## Run it

You need a recent Xcode and an iPhone with Apple Intelligence turned on, running iOS 26 or later.

1. Clone the repo and open `Jarvis.xcodeproj`.
2. In Signing & Capabilities, choose your own team and bundle identifier.
3. For Gmail, create an iOS OAuth client in Google Cloud with the `gmail.readonly` scope. Put your client ID in `Jarvis/GmailAuthManager.swift` and the matching URL scheme in `Jarvis/Info.plist`. Everything else works without this step.
4. Run it on your iPhone.

## How it works

SwiftUI for the app, and Apple's Foundation Models framework for the assistant. Each skill is a small Swift `Tool` that the model can call.

| File | What it does |
|---|---|
| `ContentView.swift` | Chat screen, quick actions, document import |
| `AssistantTools.swift` | Calendar, reminders, notes, weather and the confirm step |
| `GmailEmailTools.swift` | Reading, searching and drafting email |
| `GmailAuthManager.swift` | Google sign-in and token storage |
| `VoiceManager.swift` | Listening and speaking |
| `MyApp.swift` | App start and Siri shortcuts |

## Who made this

[Dishant Kushwaha](https://github.com/dishantkkk), as a personal project. More at [dishantkkk.vercel.app](https://dishantkkk.vercel.app).

Not connected to Apple, Google or any billionaire with a flying suit.
