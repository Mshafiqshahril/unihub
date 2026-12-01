# Deploy Push Notification MyCircle (FCM)

Function `notifyCircleMessage` hantar notif kepada ahli circle bila ada mesej baru.
Buat langkah ni **sekali sahaja**. Lepas deploy, notif berfungsi automatik.

## 1. Install Node.js
Download & install **Node.js LTS** dari https://nodejs.org (tick semua default).
Tutup & buka semula terminal, kemudian semak:

```powershell
node --version
```

## 2. Install Firebase CLI & login

```powershell
npm install -g firebase-tools
```

```powershell
firebase login
```

(Browser akan buka — login dengan akaun Google yang memiliki project `unihub-b737b`.)

## 3. Semak lokasi Firestore (PENTING)
Firebase Console → **Firestore Database** → lihat lokasi database (contoh `asia-southeast1` atau `nam5`).
Buka `functions/index.js` dan pastikan `REGION` sepadan:

| Lokasi Firestore | `REGION` |
|---|---|
| asia-southeast1 | `"asia-southeast1"` |
| nam5 (United States) | `"us-central1"` |
| eur3 (Europe) | `"europe-west1"` |
| lain-lain | nama lokasi yang sama |

## 4. Install dependency function

```powershell
cd functions; npm install; cd ..
```

## 5. Deploy

```powershell
firebase deploy --only functions
```

- Kali pertama mungkin ambil 3–5 minit (Google aktifkan API yang diperlukan).
- Kalau CLI tanya pasal **cleanup policy untuk container images**, jawab **Yes** dan
  pilih 1 hari. Ini padam image lama supaya storan Artifact Registry kekal percuma.

## 6. Uji
1. Login akaun A di phone, akaun B di emulator/phone lain. Kedua-dua join circle yang sama.
2. Benarkan izin notifikasi bila app tanya.
3. Tutup app di phone A (tekan Home).
4. Hantar mesej dari akaun B → notif keluar di phone A.
5. Tekan notif → app buka terus chat circle tu.

Lihat log function (kalau notif tak sampai):

```powershell
firebase functions:log
```

## (Pilihan) Budget alert
Google Cloud Console → **Billing → Budgets & alerts** → set bajet RM5.

## Buang selepas FYP

```powershell
firebase functions:delete notifyCircleMessage
```
