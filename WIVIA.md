# WIVIA: The Ultimate P2P File Transfer App Development Guide

**Version 1.0** | **Author:** Abin Binoy | **Technology:** Flutter & Dart

---

## 🚀 Introduction

This guide details the complete development process of **WIVIA**, a high-performance, offline Peer-to-Peer (P2P) file transfer application built with Flutter. Unlike standard apps, WIVIA utilizes deep system networking (TCP Sockets, NSD, UDP) wrapped in a stunning Glassmorphism UI.

**Key Features:**
- **Zero Internet Required:** Transfers occur over local WiFi/Hotspot.
- **Blazing Fast Speeds:** Optimized TCP streams (50MB/s+).
- **Cross-Platform Discovery:** Hybrid NSD (Network Service Discovery) + UDP Broadcast.
- **Premium UI:** Glassmorphism design system with advanced animations.

---

## 🛠️ Table of Contents

1. [Prerequisites & Setup](#1-prerequisites--setup)
2. [Project Architecture](#2-project-architecture)
3. [Android Configuration (The Critical Layer)](#3-android-configuration-the-critical-layer)
4. [Design System (Glassmorphism)](#4-design-system-glassmorphism)
5. [Core Networking (The Engine)](#5-core-networking-the-engine)
6. [Device Discovery (NSD & UDP)](#6-device-discovery-nsd--udp)
7. [Building the UI](#7-building-the-ui)
8. [Performance Optimization](#8-performance-optimization)
9. [Deployment](#9-deployment)

---

## 1. Prerequisites & Setup

### Tools Needed
- **Flutter SDK** (3.0+)
- **Java JDK 17** (Required for modern Android builds)
- **VS Code** or Android Studio
- **Android Device** for testing (Emulator doesn't support WiFi P2P well)

### Step 1: Initialize Project
```bash
flutter create wivia
cd wivia
```

### Step 2: Dependencies (`pubspec.yaml`)
WIVIA relies on specific packages for hardware access and raw performance.

```yaml
dependencies:
  flutter:
    sdk: flutter
  
  # UI & Media
  qr_flutter: ^4.1.0        # Generate QR codes for connection
  mobile_scanner: ^5.1.1    # High-speed QR scanning
  
  # System & Network
  permission_handler: ^11.3.1 # Manage complex Android permissions
  connectivity_plus: ^6.0.3   # Check WiFi status
  device_info_plus: ^10.1.0   # Get device model names
  path_provider: ^2.1.3       # Access Downloads/Documents folders
  file_picker: ^8.0.0         # Pick files to send
```

---

## 2. Project Architecture

We follow a **Service-Based Architecture** to keep logic separate from UI.

```
lib/
├── main.dart                 # App Entry Point
├── services/                 # CORE LOGIC
│   ├── wivia_network.dart    # TCP Server/Client & File Protocol
│   ├── wivia_discovery.dart  # NSD & UDP Discovery Logic
│   └── permission_helper.dart# Permission Management
├── theme/
│   └── wivia_theme.dart      # Design Tokens (Colors, Gradients)
├── widgets/
│   ├── glass_card.dart       # Reusable Glassmorphism Card
│   ├── glow_button.dart      # Animated Buttons
│   └── speedometer.dart      # Transfer Speed Visualizer
└── screens/
    ├── home_screen.dart      # Dashboard
    ├── send_screen.dart      # Sender UI
    └── receive_screen.dart   # Receiver UI
```

---

## 3. Android Configuration (The Critical Layer)

Since WIVIA deals with raw files and local networking, Android permissions are strict.

### Step 1: `AndroidManifest.xml`
Location: `android/app/src/main/AndroidManifest.xml`

You must claim permissions for WiFi, Hotspot, and Storage.

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.wivia.app">
    <!-- Network & WiFi -->
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
    <uses-permission android:name="android.permission.CHANGE_WIFI_STATE"/>
    <!-- Required for Android 12+ device discovery -->
    <uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES"
                     android:usesPermissionFlags="neverForLocation"/>

    <!-- Storage Access -->
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" 
                     android:maxSdkVersion="29"/>
    <uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>
    
    <!-- QR Scanning -->
    <uses-permission android:name="android.permission.CAMERA"/>

    <application
        android:label="WIVIA"
        android:requestLegacyExternalStorage="true"
        android:usesCleartextTraffic="true"> <!-- Required for Socket connections -->
        ...
    </application>
</manifest>
```

### Step 2: Native Kotlin Code (NSD)
Flutter's default NSD packages can be flaky. WIVIA uses a **robust native implementation** via Platform Channels.

**Location:** `android/app/src/main/kotlin/com/wivia/app/MainActivity.kt`
We use `MethodChannel` to call Android's `NsdManager`.

*Key Implementation Details:*
- **Service Type:** `_wivia._tcp.`
- **Discovery:** Listens for services and resolves IP/Port.
- **Advertising:** Broadcasts device name and dynamic port.

---

## 4. Design System (Glassmorphism)

WIVIA's UI creates a sense of depth and modernity using **Glassmorphism**.

### Core Theme (`wivia_theme.dart`)
- **Background:** Deep Space Blue (`#0A0A0F`)
- **Primary:** Electric Violet (`#6C63FF`)
- **Accent:** Cyan (`#00D9FF`)
- **Glass Effect:** White with 8% opacity + Blur.

### The Glass Card Widget
Use `BackdropFilter` with `ImageFilter.blur` to achieve the frosted glass look.

```dart
ClipRRect(
  borderRadius: BorderRadius.circular(24),
  child: BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10), // The Blur
    child: Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08), // The Tint
        border: Border.all(color: Colors.white.withOpacity(0.1)), // The Shine
      ),
      child: child,
    ),
  ),
)
```

---

## 5. Core Networking (The Engine)

This is the heart of WIVIA. We use `dart:io` **Socket** classes for raw TCP communication.

### The Protocol
To stream files reliably, we define a strict binary protocol:

| Part | Size | Description |
|------|------|-------------|
| **Header Length** | 4 bytes | Size of the filename |
| **Filename** | N bytes | UTF-8 encoded filename |
| **File Size** | 8 bytes | Size of file content (Big Endian) |
| **Data** | ... | Raw file bytes |

### The Server (`WiviaServer`)
1. **Bind:** `ServerSocket.bind(InternetAddress.anyIPv4, 0)` (Port 0 lets OS pick a free port).
2. **Listen:** Accept incoming socket connections.
3. **Parse Header:** Read the first bytes to get filename/size.
4. **Stream to Disk:** Pipe the socket stream directly to a `File.openWrite()` sink. **DO NOT** load the whole file into RAM.

**Performance Tip:** Use a buffer size of **256KB** or **512KB** for optimal throughput on mobile storage.

### The Client (`WiviaClient`)
1. **Connect:** `Socket.connect(ip, port)`.
2. **Send Header:** Construct the binary header matching the protocol above.
3. **Stream File:** Use `file.openRead()` piped to `socket.addStream()`.
4. **Flush & Close:** Ensure all bytes leave the buffer before destroying the socket.

---

## 6. Device Discovery (NSD & UDP)

Connecting devices manually by typing IPs is bad UX. WIVIA uses two methods:

### 1. QR Code (Primary Reliability)
The Receiver generates a QR code containing:
```json
{
  "wivia": "1.0",
  "ips": ["192.168.1.5", "10.0.0.2"],
  "port": 54321,
  "device": "Pixel 7"
}
```
The Sender scans this and attempts to connect to each IP until one works (`_raceToSuccess`).

### 2. Auto-Discovery (Hybrid NSD + UDP)
- **NSD (mDNS):** Uses Android's native discovery. Best for standard WiFi networks.
- **UDP Broadcast:** Falls back to broadcasting packets to `255.255.255.255` on port 4041. Best for some Hotspot scenarios where NSD might fail.

---

## 7. Building the UI

### Home Screen
- **Gradient Text:** Use `ShaderMask` on the "WIVIA" title for that liquid metal look.
- **Animations:** Use `Hero` widgets for the Send/Receive buttons to transition smoothly to the next screen.

### Send Screen (The Radar)
- **Scanner:** Embed `MobileScanner` in the top half.
- **Nearby List:** Use a `StreamBuilder` listening to `WiviaDiscovery.devicesStream` to show popping bubbles of found devices.

### Receive Screen (The Beacon)
- **QR Code:** Use `QrImageView` with the JSON payload.
- **Speedometer:** A custom painter widget that draws a progress arc based on `bytesTransferred / totalBytes`.

---

## 8. Performance Optimization

To make WIVIA feel "Premium" and fast:

1. **TCP NoDelay:** Always set `socket.setOption(SocketOption.tcpNoDelay, true)` to disable Nagle's algorithm. latency kills speed.
2. **Async Gaps:** Don't `await` inside tight loops. Use streams.
3. **Keep-Alive:** Prevent the screen from sleeping during transfer using `Wakelock` (or `KeepScreenOn` flag).
4. **Progress Throttling:** Update the UI progress bar only every 100ms. Updating it for every byte will freeze the UI thread.

---

## 9. Deployment

### Final Checklist
- [x] **Namespace:** Ensure `build.gradle` namespace matches `com.wivia.app`.
- [x] **Icons:** Verify adaptive icons (`ic_launcher.xml` and `ic_launcher_round.xml`).
- [x] **ProGuard:** Update `proguard-rules.pro` to keep your data classes from being obfuscated.

### Building
```bash
flutter clean
flutter pub get
flutter build apk --release
```

**Result:** A high-performance, beautiful, locally connected file transfer tool.

---

*Powered by Abin Binoy*
