# How to Build an Android APK from `main.dart`

A standalone `main.dart` file cannot be compiled into an Android APK on its own. You must place it inside a standard Flutter project structure so Flutter can bundle the required Android wrapper, dependencies, and build configurations.

---

## 1. Prerequisites

Ensure the following tools are installed and configured on your system:

* **Flutter SDK** (added to your system `PATH`)
* **Android Studio** (including the Android SDK and command-line tools)
* **Java Development Kit (JDK)** (typically bundled with Android Studio)

Verify your environment setup before starting by running:

```bash
flutter doctor
```

Make sure there are no critical issues reported under the **Flutter** and **Android toolchain** sections.

---

## 2. Step-by-Step Build Instructions

### Step 1: Create a New Flutter Project
Open your terminal or command prompt and generate a new Flutter project directory:

```bash
flutter create my_app
```

### Step 2: Replace the Default `main.dart`
1. Navigate into your new project folder:
   ```bash
   cd my_app
   ```
2. Open the `lib/` directory and replace the generated `main.dart` file with your own `main.dart`.

> **Note on Dependencies & Assets:** If your `main.dart` imports third-party packages (such as `http` or `provider`) or uses custom fonts/images, add them to `pubspec.yaml` and run:
> ```bash
> flutter pub get
> ```

### Step 3: Build the Release APK
From the root of your `my_app` directory, run the build command:

```bash
flutter build apk --release
```

*(Optional)* If you want smaller, architecture-specific APKs instead of one universal APK, run:
```bash
flutter build apk --split-per-abi
```

### Step 4: Locate and Install Your APK
Once the build completes, your installable APK file is saved at:

```text
my_app/build/app/outputs/flutter-apk/app-release.apk
```

Transfer this `.apk` file to an Android device and open it to install. You may need to enable **Install unknown apps** (or **Unknown Sources**) in your device's security settings.
