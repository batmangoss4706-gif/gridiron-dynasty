# Gridiron Dynasty: iPhone app

This repo turns Gridiron Dynasty into a real iPhone app (`.ipa`) and, optionally, a web app you can add to your Home Screen.

```
App/                 Swift app (full-screen game, save backup, haptics, share sheet)
Web/                 The game itself (index.html) + web-app files
project.yml          Xcode project definition (XcodeGen builds the .xcodeproj on GitHub)
.github/workflows/   build-ios.yml (makes the .ipa) and web-app.yml (GitHub Pages)
```

## 1. Put it on GitHub
1. On github.com, tap **+ → New repository**. Name it `gridiron-dynasty`. **Public** is best: macOS build minutes are free for public repos, while private repos use up your free minutes about 10x faster.
2. Open the new repo and tap **Add file → Upload files**. Upload everything from this folder, **including the hidden `.github` folder**.
   - If the `.github` folder doesn't upload (Files and Finder hide it), create it by hand: **Add file → Create new file**, name it `.github/workflows/build-ios.yml`, paste in the contents of that file from the zip, and commit. Do the same for `web-app.yml`.
3. Commit to `main`.

## 2. Build the app
1. Open the **Actions** tab → **Build iPhone app** → **Run workflow**. Builds only run when you start them, which saves Actions minutes.
2. It takes about 5 minutes. Open the finished run, scroll to **Artifacts**, and download **GridironDynasty-ipa**.
3. Unzip it to get `GridironDynasty.ipa`, then sideload it the same way you sideload your other apps.

The app runs fully offline, saves automatically, keeps a backup copy of your save in its own files, and adds light haptics to taps.

## 3. (Optional) Web app with no sideloading
1. Pages needs a **public** repo on GitHub Free (Settings → General → Danger Zone → Change visibility). Then go to **Settings → Pages → Build and deployment → Source: GitHub Actions**.
2. **Actions → Publish web app → Run workflow**.
3. In Safari on your iPhone, open `https://<your-username>.github.io/gridiron-dynasty/`, then tap **Share → Add to Home Screen**. It opens full-screen, works offline, and never expires.

## 4. Bring your current dynasty along
1. In the version you've been playing: **Coach tab → Save data → Copy save code**. If copying is blocked, the code appears in a box; select all of it and copy.
2. In the app: **Coach tab → Paste a save**, paste the code, and tap **Load**.
3. In the app, **Copy save code** opens the share sheet, so you can save backups to Files or AirDrop them.

## Updating the game later
Replace `Web/index.html` with the new version and commit. Then run **Build iPhone app** (and **Publish web app**, if you use it) when you want a new build.
