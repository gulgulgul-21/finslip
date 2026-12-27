# Money Track — แอปบันทึกรายรับรายจ่าย + อ่านสลิปธนาคารไทยอัตโนมัติ (Offline 100%)

**Money Track** คือแอปบันทึกรายรับรายจ่ายสไตล์ Pure Minimal พัฒนาด้วย **Flutter (Dart)** เน้นความเป็นส่วนตัว 100% (เก็บข้อมูลในเครื่องด้วย SQLite ไม่อัปโหลดสลิปขึ้นเซิร์ฟเวอร์) พร้อมระบบอ่านสลิปธนาคารไทยอัตโนมัติและจำแนก **โอนระหว่างบัญชีตัวเอง (Transfer)** กับ **ใช้เงินจริง (Real Spend)** แบบ Offline

---

## ฟีเจอร์เด่น (Key Features)

- **อ่านสลิปธนาคารไทยอัตโนมัติ (100% Offline)**:
  - ถอดรหัส **PromptPay / Bank of Thailand MiniQR (EMVCo TLV)** ระบุรหัสธนาคารและเลขที่อ้างอิง (`TransRef`) แม่นยำ + ป้องกันรายการซ้ำ
  - อ่านข้อความด้วย **Google ML Kit OCR** บนเครื่อง แกะยอดเงิน, วันที่/เวลา (รองรับปี พ.ศ. 2 หลัก/4 หลัก), ชื่อร้านค้า และคัดกรองค่าธรรมเนียม `0.00`
  - สแกนโฟลเดอร์สลิปธนาคารอัตโนมัติ (`K PLUS`, `SCB EASY`, `Krungthai NEXT`, `BangkokBank`, `KMA`, `ttb`, `MAKE`, `MyMo`, `TrueMoney`)
  - รองรับการกด **แชร์สลิปจากแอปธนาคาร** เข้ามาที่ FinSlip โดยตรง (`ACTION_SEND`)
  - ระบบเรียนรู้ **กฎจัดหมวดหมู่ร้านค้าอัจฉริยะ** (Smart Merchant Auto-Category Rules)
- **จัดการการเงินครบวงจร**:
  - หลายกระเป๋าเงิน / บัญชีธนาคาร / บัตรเครดิต / E-Wallet พร้อมโอนระหว่างบัญชี
  - กราฟวิเคราะห์แบบ Interactive (`fl_chart`): สัดส่วนรายจ่าย Donut Chart, แนวโน้มรายรับ-รายจ่าย 6 เดือน, กราฟรายจ่ายรายวัน, อัตราการออม และ Top Merchants
  - ตั้งงบประมาณรายเดือน (รวม/รายหมวด), เป้าหมายการออม (Savings Goals), และรายการประจำอัตโนมัติ (Recurring / Subscriptions)
- **ความปลอดภัย & สำรองข้อมูล**:
  - ล็อกแอปด้วย **PIN 4 หลัก (SHA-256)** และ **ลายนิ้วมือ / ใบหน้า (Biometrics)**
  - โหมดซ่อนยอดเงิน (Privacy Eye Toggle)
  - สลับภาษา **ไทย / English** และธีม **Dark / Light / System**
  - ส่งออก **CSV (UTF-8 BOM เปิดใน Excel ภาษาไทยไม่เพี้ยน)** และ **Backup / Restore JSON**

---

## วิธีติดตั้งแอปบนมือถือ Android

### วิธีที่ 1: ติดตั้งจากไฟล์ APK โดยตรง (ง่ายที่สุด ไม่ต้องลงเครื่องมือพัฒนา)
1. ดาวน์โหลดไฟล์ `app-release.apk` (หรือไฟล์ `app-arm64-v8a-release.apk` สำหรับมือถือ Android รุ่นใหม่) ลงบนมือถือ Android
2. แตะที่ไฟล์ `.apk` ที่ดาวน์โหลดมา
3. หาก Android แจ้งเตือนความปลอดภัย ให้กด **การตั้งค่า (Settings)** → เปิด **อนุญาตจากแหล่งนี้ (Allow from this source)**
4. กด **ติดตั้ง (Install)** แล้วเปิดใช้งาน **FinSlip** ได้ทันที

### วิธีที่ 2: บิลด์และรันจากซอร์สโค้ดด้วย Flutter (สำหรับนักพัฒนา)
ต้องติดตั้ง [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.24+ / แนะนำ 3.50+) และ Android Studio / Android SDK ก่อน:

```bash
# 1. โคลนโปรเจกต์
git clone https://github.com/gulgulgul-21/finslip.git
cd finslip

# 2. ดาวน์โหลดแพ็กเกจ
flutter pub get

# 3. รันทดสอบบนมือถือ Android ที่เสียบสาย USB (เปิด USB Debugging แล้ว)
flutter run

# 4. บิลด์ไฟล์ APK สำหรับติดตั้งจริง (ขนาดเล็กลงแยกตาม CPU)
flutter build apk --release --split-per-abi
```

ไฟล์ APK ที่ได้จะอยู่ที่:
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (สำหรับมือถือ Android 64-bit ส่วนใหญ่)
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (สำหรับมือถือรุ่นเก่า 32-bit)

### วิธีที่ 3: ดาวน์โหลด APK อัตโนมัติจาก GitHub Actions
ทุกครั้งที่มีการ Push โค้ดขึ้น Branch `main` ระบบ GitHub Actions (`.github/workflows/build-apk.yml`) จะบิลด์ไฟล์ APK ให้อัตโนมัติ สามารถเข้าไปดาวน์โหลดได้ในแท็บ **Actions → Build Android APK → Artifacts**
