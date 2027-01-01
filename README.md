# Homeroom

Canvas to-dos and Home Access Center (HAC) grades in one iPhone app.

## Run it
You need a Mac with Xcode 16 or newer, and iOS 17 or newer.

1. Open `Homeroom.xcodeproj`.
2. Click the Homeroom project, then **Signing & Capabilities**. Pick your Apple ID as Team.
   If Xcode says the bundle ID is taken, change `com.example.homeroom`.
3. Choose your iPhone (or a simulator) and press Run.
4. In the app, open **Settings**, enter both school addresses, and sign in to each.
   Tap **Done** after you see your dashboard.

With a free Apple ID, the app on your phone stops opening after 7 days. Run it again from Xcode.

## What's inside
- Home: courses, bell schedule (you type in the times), and your HAC attendance, schedule and report pages
- To-Do: list and calendar; the checkbox also ticks the item off in Canvas
- Grades: marking periods, what-if calculator, weighted and unweighted GPA estimate
- Inbox: Canvas notifications and messages
- Settings: light, dark or system appearance, and a color theme

## Good to know
- You sign in on the school's own pages. The app stores no password; grades are cached on the phone.
- You may need to sign in again after closing the app.
- Google sign-in often refuses to work inside an app's browser.
- The HAC reader depends on the page layout. If grades don't show, edit `Homeroom/HACScript.swift`.
- What-if and GPA are estimates. Your district's official numbers win.
- This is for personal use. Before sharing it widely, ask your district, and use Canvas's official OAuth login.
