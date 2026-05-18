# ✈️ Pilot's Diarium

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white)](https://flutter.dev/)
[![Firebase](https://img.shields.io/badge/firebase-%23039BE5.svg?style=for-the-badge&logo=firebase)](https://firebase.google.com/)
[![SQLite](https://img.shields.io/badge/sqlite-%2307405e.svg?style=for-the-badge&logo=sqlite&logoColor=white)](https://sqlite.org/index.html)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](https://opensource.org/licenses/MIT)

> **The objective is simple: To become the best free, open-source aviation logbook available in the market.**

Open-source projects like Pilot's Diarium empower aviators to own and monitor their flight times on both Android and iOS, completely eliminating the dependence on major, subscription-heavy corporate flight log providers. 

Built with a minimalist, ultra-modern dark aesthetic, Pilot's Diarium is designed to feel like a premium tool for professional and student pilots alike.

---

## ✨ Key Features

* **Local-First Architecture:** Lightning-fast offline logging powered by SQLite. Log your flights right on the ramp, even without an internet connection.
* **Seamless Cloud Sync:** Dual-sync functionality with Firebase Firestore ensures your data is safely backed up to the cloud the moment you get a signal.
* **Digital Endorsement Wallet:** A built-in wallet for student pilots and CFIs to track signatures, monitor 90-day solo endorsements, and ensure strict FAR Part 61 compliance before takeoff.
* **Aviation API Integrations:** Hooks into external aviation APIs to enrich your flight data and keep your logbook connected to the real world.
* **The Hangar:** A dedicated, visually sleek fleet management system to track the specific aircraft types and tail numbers you fly.
* **Smart Compliance Dashboard:** Automatically tracks your FAR 61.57 currencies (Day/Night passenger, IFR approaches) and alerts you when your Medical Certificate or Flight Review (BFR) is expiring.
* **Premium Aesthetic:** A clean, professional, pitch-black UI designed to reduce eye strain in the cockpit.

---

## 📸 Screenshots

*(Replace these placeholder links with actual screenshots of your app once uploaded to your repository!)*

| The Dashboard | The Hangar | Flight Logging |
|:---:|:---:|:---:|
| <img src="link_to_dashboard_image.png" width="250"/> | <img src="link_to_hangar_image.png" width="250"/> | <img src="link_to_logging_image.png" width="250"/> |

---

## 🛠️ Tech Stack

* **Frontend:** Flutter & Dart
* **Local Database:** SQLite (`sqflite`)
* **Backend & Cloud Backup:** Firebase (Cloud Firestore & Authentication)
* **Architecture:** Custom hybrid local/cloud state management

---

## 🚀 Getting Started (For Developers)

Want to contribute to Pilot's Diarium? This project is built using Flutter.

### Prerequisites
* Flutter SDK (Latest Stable)
* Dart SDK
* A Firebase Project (for cloud sync testing)

### Installation
1. Clone the repository:
   ```bash
   git clone [https://github.com/BlackBeltKidd/pilot_diarium.git](https://github.com/yourusername/pilot_diarium.git)