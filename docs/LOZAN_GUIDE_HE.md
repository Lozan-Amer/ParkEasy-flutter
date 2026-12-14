# מדריך התחלה ושילוב ללוזאן

המדריך מסביר איך להתחיל לעבוד על שלושת הפיצ׳רים שלך בתוך הפרויקט הקיים,
אילו קבצים לשנות, ואיך הם מתחברים לפיצ׳רים של גזל.
הקוד של הפיצ׳רים שלך **לא** נכתב כאן. יש רק נקודות חיבור מוכנות.

| # | הפיצ׳ר שלך | דרישות | מסך |
|---|-----------|--------|-----|
| 4 | הרשמה, כניסה ויציאה | FR-1, FR-3 | S-1 |
| 5 | דיווח על חניה פנויה (תוקף ודיוק) | FR-10 עד FR-12 | S-4 |
| 6 | ״נתפסה״ וביטול הדיווח שלי | FR-15, FR-26 | בתוך S-5 |

---

## 1. התקנה (פעם אחת)

1. **Flutter 3.47 ומעלה**, ‏Android Studio ואמולטור Android.
   מריצים `flutter doctor` ומוודאים שאין שגיאות ב־Android.
2. **מיקום התיקייה:** בתיקייה קצרה בלי אותיות בעברית ומחוץ ל־OneDrive,
   למשל `C:\dev`. ‏Gradle נכשל בנתיב עם עברית.
3. **Git:** מגדירים את הזהות שלך, כדי שהקומיטים ייזקפו לחשבון שלך:
   ```
   git config --global user.name "Lozan Amer"
   git config --global user.email "<המייל של חשבון GitHub שלך>"
   ```
4. **שכפול והתקנת חבילות:**
   ```
   cd C:\dev
   git clone https://github.com/Ghazal-AbuShibly/ParkEasy-Flutter.git
   cd ParkEasy-Flutter
   flutter pub get
   ```
5. **קובץ הגדרות:** מעתיקים את `.env.example` ל־`.env` וממלאים
   `SUPABASE_URL` ו־`SUPABASE_PUBLISHABLE_KEY`. גזל תעביר לך את הערכים
   **בהודעה פרטית**, לא דרך GitHub.
   אפשר להוסיף חשבון בדיקה שלך (`DEV_TEST_EMAIL`, `DEV_TEST_PASSWORD`)
   לכפתור ״כניסת פיתוח״ הזמני.
   **לעולם לא מעלים את `.env` ל־GitHub.** הקובץ כבר מופיע ב־`.gitignore`.
6. **הרצה:**
   ```
   flutter run --dart-define-from-file=.env
   ```
   ב־VS Code אפשר פשוט F5. אמור להופיע מסך הכניסה הזמני
   (״מסך הכניסה וההרשמה ייבנה בפיצ׳ר של לוזאן״).
7. **בדיקה שהכול תקין:**
   ```
   flutter analyze
   flutter test
   ```
   צריך לראות `No issues found` ו־`All tests passed` (‏123 בדיקות).

---

## 2. עבודה ב־Git

- לא עובדים ישירות על `main`. לכל פיצ׳ר ענף משלו:
  ```
  git checkout main
  git pull
  git checkout -b feature/lozan-auth
  ```
  שמות מוצעים: `feature/lozan-auth`, ‏`feature/lozan-report-spot`,
  ‏`feature/lozan-report-actions`.
- קומיטים קטנים עם הודעה ברורה, מהחשבון שלך.
- לפני מיזוג: `flutter analyze` בלי בעיות ו־`flutter test` עובר.
  פותחים Pull Request, וגזל עוברת עליו.
- `git status` לפני כל קומיט: לוודא ש־`.env`, ‏`release.env`
  וקבצי APK לא מופיעים.

---

## 3. איך הפרויקט בנוי

```
lib/
  main.dart                 חיבור ל־Supabase (משותף)
  core/                     הגדרות, עיצוב, שעון השרת (משותף)
  models/parking_report.dart  מודל הדיווח (משותף)
  features/
    auth/                   ← שלך: auth_gate.dart (משותף), login_screen.dart
    home/ map/ search/      של גזל: מסך ראשי, מפה, חיפוש יעד
    list/ details/ navigation/  של גזל: רשימה, פרטי דיווח, ניווט
    report_spot/            ← שלך: תיקייה חדשה (פיצ׳ר 5)
    report_actions/         ← שלך: תיקייה חדשה (פיצ׳ר 6)
```

**הכלל:** כותבים רק בתיקיות שלך. בקבצים של גזל משנים **רק** בשורות
שמסומנות `INTEGRATION (Lozan, ...)`, כמו שמוסבר בהמשך.

---

## 4. פיצ׳ר 4: הרשמה, כניסה ויציאה (FR-1, FR-3)

**קבצים שמשנים:**

| קובץ | מה עושים |
|------|----------|
| `lib/features/auth/login_screen.dart` | מחליפים את התוכן הזמני בטופס כניסה והרשמה אמיתי. |
| קבצים חדשים ב־`lib/features/auth/` | למשל `auth_service.dart` לקריאות ל־Supabase Auth. |
| `lib/features/home/home_screen.dart` | **רק** בשורה `INTEGRATION (Lozan, FR-3)`: מחליפים את `DevSignOutButton` בכפתור היציאה שלך. |

**איך זה מתחבר:**
- `AuthGate` (‏`auth_gate.dart`) מאזין למצב ההתחברות של Supabase.
  כשיש משתמש מחובר הוא מציג את המפה, וכשאין, את `LoginScreen`.
- לכן **אחרי כניסה מוצלחת לא מנווטים לשום מקום.** מספיק
  `signInWithPassword` או `signUp`, ו־AuthGate פותח את המפה לבד.
  ביציאה מספיק `Supabase.instance.client.auth.signOut()`.
- שומרים על השם `LoginScreen` ועל הפרמטר `config`, כי AuthGate יוצר אותו כך.
- בסוף הפיצ׳ר מוחקים את `lib/core/dev/dev_session_buttons.dart` ואת
  השימושים בו (כפתור ״כניסת פיתוח״ הזמני), יחד עם גזל.

---

## 5. פיצ׳ר 5: דיווח על חניה פנויה (FR-10 עד FR-12)

**קבצים:** תיקייה חדשה `lib/features/report_spot/`, למשל
`report_spot_screen.dart` (מסך S-4) ו־`report_spot_service.dart`
(שמירה בטבלה `parking_spots`).

**החיבור למפה** (קובץ של גזל, `home_screen.dart`, בשורה
`INTEGRATION (Lozan, FR-10)`):
- מוסיפים שם את הכפתור ״דווח על חניה פנויה״.
- הכפתור פעיל רק כש־`_phase == LocationPhase.located`, כלומר כשהמיקום ידוע (FR-5).
- הוא פותח את המסך שלך עם `Navigator.push`.
- כשהמסך שלך שומר דיווח, הוא חוזר עם `Navigator.pop(context, true)`,
  ואז המפה קוראת ל־`_loadReports(_userPosition!)` והדיווח החדש מופיע.

**הנתונים** (מודל משותף `lib/models/parking_report.dart`):
- סוג חניה: `PaymentType` (‏`free`, ‏`metered`, ‏`paid_lot`, ‏`private`).
- זמן פינוי צפוי בעמודה `duration_minutes` (‏1 עד 60).
- סטטוס פעיל: `ParkingReport.activeStatus` (הערך `'available'`).
- **זמן ותוקף:** לא משתמשים ב־`DateTime.now()` להחלטות על תוקף.
  משתמשים ב־`ServerClock.instance.now()` (‏`lib/core/time/server_clock.dart`).
  הוא מחזיר את שעת השרת, ושעון שגוי בטלפון לא משפיע עליו. אם הוא מחזיר
  `null`, עדיף שהשרת יחשב את `expires_at`.
- לא משנים את מבנה מסד הנתונים ב־Sprint 01. אם צריך שינוי, כותבים אותו
  כשאלה פתוחה ב־PRD ומחליטות יחד.

---

## 6. פיצ׳ר 6: ״נתפסה״ וביטול הדיווח שלי (FR-15, FR-26)

**קבצים:** תיקייה חדשה `lib/features/report_actions/`, למשל
`report_actions_bar.dart` עם הכפתורים ״נתפסה״ ו״בטל דיווח״.

**החיבור למסך הפרטים** (קובץ של גזל,
`lib/features/details/report_details_sheet.dart`, בשורה
`INTEGRATION (Lozan, FR-15 / FR-16 / FR-26)`):
- מוסיפים שם ווידג׳ט אחד שלך, למשל `ReportActionsBar(report: report)`,
  מתחת לכפתור ״נווט״. ‏״דיווח שגוי״ (FR-16) לא בתכולה של Sprint 01.
- אחרי פעולה מוצלחת סוגרים את המסך עם `Navigator.pop(context, true)`.
  המפה של גזל כבר מטפלת בזה: היא טוענת מחדש והדיווח נעלם מהמפה ומהרשימה.
- ״בטל דיווח״ מוצג רק לבעלת הדיווח (`report.userId` מול המשתמש המחובר).
- ערך הסטטוס המבוטל נכתב כטקסט `'cancelled'`.

---

## 7. בדיקות ו־PRD

- כל פיצ׳ר מקבל בדיקות ב־`test/features/<התיקייה שלך>/`. אפשר להשתמש
  בעזרים הקיימים ב־`test/helpers/` (‏`makeReport`, שירותים מזויפים).
- ה־PRD של כל פיצ׳ר נכנס ל־`docs/prd/` (פורמט: תרגול 1, סעיף 08),
  ומעדכנים את הטבלה ב־`docs/prd/README.md` ובקובץ ה־README הראשי.
- המסמכים של גזל ב־`docs/prd/` הם דוגמה למבנה.

## 8. אבטחה, בקצרה

- מפתחות, סיסמאות ו־`.env` לא עולים ל־GitHub.
- רק המפתח הציבורי (publishable) של Supabase. מפתח `service_role` לא נכנס לאפליקציה.
- לא יוצרים דיווחים מטעים בפרויקט החי. לבדיקות משתמשים בחשבון בדיקה,
  ומבטלים דיווח בדיקה מיד אחרי הבדיקה.

## 9. מסמכים נוספים

- `README.md`: התקנה והרצה (באנגלית).
- `docs/INTEGRATION.md`: אותם חוזי שילוב, באנגלית.
