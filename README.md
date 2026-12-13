# Director

Director is an iPhone app for filmmakers. It has three tools:

- **Viewfinder**: see your shot through the iPhone camera as it would look on a real cinema camera and lens.
- **Sun & Moon**: plan natural light for a place and a day.
- **Scout**: keep your locations, photos, notes and shot lists in one place, and share them as a PDF report.

It is written in Swift with SwiftUI. It runs on iPhone (and iPad) with iOS 18 or later.

## Who it is for

Directors, cinematographers, photographers, location scouts and anyone who plans a shoot: on a tech scout, on set, or at home before the shoot day.

## Why it exists

<!-- Owner: edit this paragraph in your own words if you like. -->
Director was made by a film director as a working tool for the field: to frame a shot with the camera and lens you will really use, to know when and where the light will be, and to keep every location of a project together. It works on the phone you already carry.

## Features

**Viewfinder**
- 12 cinema camera bodies with their recording areas (sensor sizes), or a custom sensor size.
- Generic prime, zoom and anamorphic lens sets, plus manufacturer lens series with published focal lengths and squeeze.
- Focal reducer (0.71× and 0.64×) and anamorphic squeeze settings.
- Frame lines: 1.33, 1.66, 16:9, 1.85, 2.0, 2.39, 9:16 or a custom ratio, with an adjustable mask.
- Overlays: rule of thirds, golden ratio, grid, center cross, action safe (90%), title safe (80%) and a horizon level.
- Exposure compensation, white balance and an exposure/focus lock; tap the image to focus.
- Looks for previewing a grade (warm, cool, teal & orange, bleach bypass, mono, day for night) and your own imported `.cube` 3D LUTs.
- Capture framed photos and short silent reference clips (up to 3 minutes), save them to Photos or attach them to a Scout location.
- Camera kits: save a camera, lens and frame line setup, and share it with another phone as a QR code.
- A field-of-view calibration for your own iPhone.

**Sun & Moon**
- Dawn, sunrise, golden hour, blue hour, solar noon, sunset, dusk, moonrise, moonset and moon phase, calculated on the phone.
- A light timeline you can scrub through the day, and a map of the place (with sun and moon direction lines in Pro).
- Sky AR: the day's sun path, the equinox and both solstices drawn over the live camera.
- A 10-day weather forecast (Apple WeatherKit).
- Golden hour reminders and a golden hour countdown on the Lock Screen and Dynamic Island.

**Scout**
- Projects and a reusable Library of locations.
- For each location: GPS pin, address, rating, photos and frames, contacts, a tech scout checklist, notes, voice notes (up to 2 minutes), a relative noise meter and a shot list.
- The planned shoot day's light for each location, with a shooting direction from the compass.
- Compare locations side by side.
- Export a PDF scout report, or all photos as a ZIP file.

**Also**
- A Home screen with a countdown to the next light, your camera setup, today's light, the weather (Pro) and recent locations.
- Widgets: Golden hour, Light dial, Light today, Moon and Quick tools.
- Optional lock with Face ID, Touch ID or passcode.
- Dark or light appearance, metric or imperial units.
- English and French.

**Free and Pro.** The app has a free plan and a Pro plan (monthly, yearly or lifetime, through Apple's StoreKit). Free includes two cameras (Sony FX3 and ARRI ALEXA 35), the generic spherical primes, the 16:9 and 2.39 frame lines, today's light at your current position, one project and three locations. Pro unlocks the rest, for example all cameras and lenses, any date and place, Sky AR, weather, reminders, video clips, comparison and ZIP export. Free photos and PDF reports carry a watermark.

## Screenshots

<p>
  <img src="docs/screenshots/home.png" width="250" alt="Home: countdown to golden hour and camera setup">
  <img src="docs/screenshots/sun-and-moon.png" width="250" alt="Sun &amp; Moon: today's light and time scrubber">
  <img src="docs/screenshots/scout.png" width="250" alt="Scout: map and list of locations">
</p>

Taken in the iOS Simulator on the free plan, with sample locations. The Viewfinder needs a real camera, so it is not shown.

## Install and run

You need a Mac with **Xcode 27** (this project was built and tested with Xcode 27.2). The app's minimum version is **iOS 18.0**. There are no third-party packages to install.

1. Download or clone this repository.
2. Open `Director.xcodeproj` in Xcode.
3. Choose a scheme at the top of the Xcode window:
   - **Director Local Purchases**: use this to try the Pro features. It uses the `Director.storekit` test file, so purchases are simulated by Xcode and cost nothing.
   - **Director**: the normal app. It asks the App Store for the real products, which will not be found unless you set up the same products for your own app in App Store Connect.
4. Choose an iPhone simulator and press Run.

The Simulator has no camera, compass or AR, so the Viewfinder, Sky AR and compass features need a real iPhone.

**On a real iPhone.** The project has no signing team set. In Xcode, open the project, go to *Signing & Capabilities* and choose your own team for the `Director` and `DirectorWidgets` targets. Change the bundle identifier `com.said.director` to one of your own (the widget's identifier must start with the app's identifier, for example `com.yourname.director.widgets`).

**Weather.** The forecast uses Apple WeatherKit. WeatherKit needs a paid Apple Developer Program membership and the WeatherKit capability enabled for your app identifier. Without it, the weather request fails and the app shows "Weather is unavailable right now. Your light plan is still available." Everything else keeps working, because sun and moon times are calculated on the phone. If Xcode cannot sign the app because of the WeatherKit capability (for example with a free personal team), remove that capability in *Signing & Capabilities*.

**Regenerating the project.** `Director.xcodeproj` is generated by a script. If you add or remove Swift files, run:

```sh
python3 scripts/create-project.py
```

This rewrites the project file, so changes made in Xcode's project settings (such as your team or bundle identifier) are lost. To keep them, put them in `scripts/create-project.py` (`DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER`).

**Tests.** From the Terminal (replace the simulator name with one you have):

```sh
xcodebuild -project Director.xcodeproj -scheme 'Director Local Purchases' \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO test
```

Code style is set in `.swift-format`.

## How to use

The app opens on **Home**. A bar at the bottom opens the three tools.

### Viewfinder

1. Tap the button that shows the camera name and recording format to open the camera setup. Choose your camera body and recording mode.
2. Choose a lens set, then pick a focal length on the strip at the bottom, or swipe left or right on the image to change lens.
3. Choose a frame line (for example 2.39) and the overlays you want.
4. Tap the image to focus. Open the image controls for exposure, white balance or a look.
5. Press the shutter to capture a framed photo (or switch to video for a short reference clip). Review your frames, save them to Photos or attach them to a Scout location.
6. Save the setup as a camera kit to switch back to it in one tap, or share it as a QR code.

### Sun & Moon

1. Tap **Current GPS** to use where you are, or (Pro) search for an address.
2. Choose the shoot date and time, then scrub the light timeline to see where the sun is.
3. Read the day's light events (golden hour, sunset, blue hour and more) and the moon card.
4. Tap **Sky AR** (Pro) and hold the phone up to see the sun's path in the sky. Drag sideways to correct the compass if needed.
5. (Pro) Check the weather and set golden hour reminders for the place.

### Scout

1. Create a project, or add locations straight to the Library.
2. Tap **New location**: give it a name, an address and coordinates (or tap **Use current GPS**).
3. On the location page, add photos (from the Viewfinder or from Photos), contacts, checklist items, notes, voice notes and a shot list. Set the planned shoot day to see its light.
4. In the list of all locations, use **Compare locations** (Pro) to put two or more locations side by side.
5. Tap **Export scout report** to make a PDF, or export all photos as a ZIP (Pro), and share them with the share sheet.

## Privacy

- There are no accounts, ads, analytics or tracking. The app uses no third-party SDKs.
- Your projects, locations, photos, notes and voice notes are stored only on your device. They are not synced to iCloud by the app. Device backups may include them.
- Sun and moon calculations run on the phone and need no internet.
- Some features contact Apple services over the internet: address search and place lookup, maps, map images in PDF reports, the weather forecast (WeatherKit), and purchases and the rating prompt (StoreKit).
- Links in the app (privacy policy, terms, manufacturer pages, support email, WhatsApp) open only when you tap them.
- Camera, location, microphone, motion, Photos, notifications and Face ID are asked for only when you use a feature that needs them.

## Trademarks

Camera and lens names in the app, such as ARRI, RED, Sony, Canon, Blackmagic Design, ZEISS, Cooke, Leitz, Sigma, Atlas and DZOFilm, are trademarks of their owners. They are used only to describe the equipment. Director is not affiliated with, sponsored or endorsed by any of these companies. Apple, iPhone, iPad and WeatherKit are trademarks of Apple Inc.

## License

The source code is released under the [MIT License](LICENSE).

The name "Director" and the app icon are not covered by this license and may not be reused for your own apps or products. If you publish your own version, please give it a different name and icon.
