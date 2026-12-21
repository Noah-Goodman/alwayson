# AlwaysOn

A menu bar toggle that keeps your Mac awake with the lid closed.

Requires macOS 14+ and an admin account.

## Install

### Download

1. Download [AlwaysOn.zip](https://github.com/Noah-Goodman/alwayson/releases/download/v1.1/AlwaysOn.zip) ([v1.1](https://github.com/Noah-Goodman/alwayson/releases/tag/v1.1)) and unzip it.
2. Move `AlwaysOn.app` to Applications.
3. Open it. macOS will block it because it isn't notarized: go to **System Settings › Privacy & Security** and click **Open Anyway**.

   Or, in Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/AlwaysOn.app
   ```

### Build with Xcode

Requires Xcode 16+.

1. Clone this repo.
2. Open `AlwaysOn.xcodeproj`.
3. Choose **Product › Archive**, then **Distribute App › Custom › Copy App**, and move `AlwaysOn.app` to Applications.

### Build in Terminal

Requires Xcode 16+. From the repo folder, this builds a universal app that runs on Apple Silicon and Intel:

```bash
xcodebuild -project AlwaysOn.xcodeproj -scheme AlwaysOn -configuration Release -derivedDataPath build ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
```

```bash
ditto build/Build/Products/Release/AlwaysOn.app /Applications/AlwaysOn.app
```

### Command-line tool only

```bash
cc -o alwayson program.c
```

```bash
./alwayson 1   # on
./alwayson 0   # off
```

## First run

Click the cup in the menu bar. Enter your Mac password once to skip the password prompt on every toggle; it isn't stored.

Optional: to fall back to your iPhone's hotspot when Wi-Fi drops, click **Open** next to Autoconnect hotspot and set **Ask to join hotspots** to **Automatic**.

## Uninstall

Quit AlwaysOn, delete it from Applications, then:

```bash
sudo rm /etc/sudoers.d/alwayson
```
