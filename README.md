# CanvasInstructure 2.0 — iPhone & iPad (Xcode)

A native **SwiftUI** rebuild of `CanvasInstructure2.0.com.html` — not a WebView
wrapper. It runs on **iPhone and iPad** from one target:

- **iPad (regular width):** sidebar + detail (`NavigationSplitView`)
- **iPhone (compact width):** tab bar — Dashboard · Courses · Calendar · Inbox · More

## Open it in Xcode

1. Unzip this folder.
2. Double-click **`CanvasInstructure.xcodeproj`**.
3. Pick an iPhone or iPad simulator (or your device), then press **▶ Run** (`⌘R`).

Requires **Xcode 14+** (project file is written in the older Xcode 12 format
on purpose, so Xcode 13–16 can all open it) targeting **iOS 16+**.
No CocoaPods / Swift Package dependencies — everything is built in.

## First run on a real device

1. Open **Settings → Apple ID → Developer** on the phone and sign in with your Apple ID.
2. In Xcode: select the **CanvasInstructure** target → **Signing & Capabilities**.
3. Tick **Automatically manage signing** and choose your **Team**.
4. If prompted, change the bundle ID from `com.canvasinstructure.app` to one
   only you own, then Run again.

## What's inside

| Web version | Native version |
|---|---|
| Sidebar / mobile menu | Sidebar on iPad, tabs on iPhone |
| Dashboard: featured course, course grid, coming up, announcements | `DashboardView` |
| Courses: All / Current / Starred / Past + search | `CoursesView` |
| Calendar: Dec 2026 month, day agenda | `CalendarView` |
| Inbox with unread badges | `InboxView` + `MessageDetailView` |
| Course detail: Home / Modules / Assignments / Grades | `CourseDetailView` |
| History, Help & Support | `OtherViews.swift` |
| API & Sync (`fisd.instructure.com`) | `APIView` + `CanvasAPIClient` — native `URLSession` calls, so **no local proxy / `server.py` needed** |

All demo data (your 9 current courses, grades, announcements, inbox and
calendar events, plus the Business course's Unit 1 / Unit 2 modules) is in
`DemoData.swift`. Star/unstar, search, filters, inbox read state, dark mode
and the API token (saved in `UserDefaults`) all work offline.

## Connecting live Canvas data

1. In the app: **API & Sync**.
2. Paste your instance URL (`https://fisd.instructure.com`) and an access token
   (Canvas → Account → Settings → Access Tokens → + New Access Token).
3. **Save & test connection**, then **Sync now**. The app fetches
   `/api/v1/courses` directly. To fully replace demo courses with live
   assignments/modules, extend `CanvasAPIClient` and `CanvasStore.syncNow()`.

## Project layout

```
CanvasInstructure.xcodeproj/
CanvasInstructure/
  CanvasInstructureApp.swift   @main entry point
  RootView.swift               iPad split view / iPhone tabs
  Models.swift · DemoData.swift · Theme.swift
  CanvasStore.swift            app state (search, stars, inbox, sync)
  CanvasAPIClient.swift        Canvas REST API
  Components.swift             course cards & artwork
  DashboardView / CoursesView / CalendarView / InboxView
  CourseDetailView.swift · OtherViews.swift (History, Help, API)
  Assets.xcassets/ · Info.plist
```

## Notes

- The original HTML preview's Base44 / auth / Cloudflare scripts were dropped —
  this is a standalone demo app, not a wrapper around that hosted preview.
- Dates default to the demo week (Dec 21–27, 2026) to match the original data.
- To change the student name or school, edit `DemoData.studentName` / `schoolName`.
