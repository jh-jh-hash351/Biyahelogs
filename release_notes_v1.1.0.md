## 🚀 BiyaheLog v1.1.0 - Cloud Sync Release

### New Features
- **Firebase Cloud Sync** - Sync vehicles & logs across devices
- **Firebase Auth** - Sign in with email/password
- **Offline-first** - Local SQLite primary, Firestore mirror
- **Admin Dashboard** - Monitor all accounts from laptop
- **1-Hour Edit Window** - Edit logs within 1 hour of creation
- **Auto Online/Offline Mode** - Auto-switch when WiFi connects/disconnects
- **Network Status Indicator** - Real-time connection status in Settings

### 1-Hour Edit Feature
- Tap clock icon in Recent Logs to filter last 1 hour
- Edit/delete logs within 1 hour of creation
- After 1 hour, logs become read-only for data integrity

### Auto Online/Offline Mode
- Automatically detects WiFi/mobile/ethernet connection
- When online: Starts monitoring server, enables cloud sync
- When offline: Queues changes, waits for reconnection
- Real-time status badge in Settings → Admin Monitoring

### Login Options
- **LOCAL** - 100% offline, data stays on device
- **CLOUD SYNC** - Firebase sync across devices

### Admin Dashboard
Access at: https://jh-jh-hash351.github.io/Biyahelogs/
- Sign in with same Firebase account
- View all vehicles, logs, stats in real-time
- Retro terminal UI

### Installation
1. Download `Biyahelogs_v1.1.0.apk`
2. Enable "Install unknown apps" for browser
3. Install & open
4. Choose "CLOUD SYNC" → Sign up with email
5. Add vehicle & start logging