==============================================================================
NFSU2 Settings v1.0 — All-in-One TUI Tool for R36H / R36S (playOS / ArkOS)
==============================================================================

เครื่องมือรวมศูนย์สำหรับตั้งค่า Need for Speed: Underground 2 บนเครื่อง R36H / R36S
รวม 3 เครื่องมือเดิม (`NFSU2_Thai.sh`, `NFSU2_Controls.sh`, `NFSU2_Graphics.sh`)
ไว้ในไฟล์เดียว (`NFSU2_Settings.sh`) เพื่อให้เมนู TOOLS เหลือเพียง 1 ไอคอน

โครงสร้างเมนูหลัก (4 หมวด)
------------------------------------------------------------------------------
  1. Graphic   — Graphics Profile (Potato 1-3 / Performance / Balanced / Quality),
                 Resolution, FPS Limit, Draw Distance, Texture Size,
                 Car Reflect Rate, Player / AI / Traffic Car Detail
  2. Controls  — PS2 Classic / Modern Trigger / Custom / Reset (Config & Save)
  3. Language  — เลือกภาษา (English / Spanish / French / German / Italian / Thai*),
                 Subtitles (On / Off / Auto), Install / Re-install / Uninstall Thai*
  4. Other     — Skip / Restore Intro Movies (Fast Boot), Title Attract Mode

* หมายเหตุ: ตัวเลือกภาษา `Thai` และเมนู Install / Re-install / Uninstall NFSU2 Thai
  จะซ่อนอัตโนมัติหากไม่พบไฟล์ `Thailand.bin` / `LanguageTextures.bin`

วิธีติดตั้ง (playOS / ArkOS / dArkOS)
------------------------------------------------------------------------------
1. คัดลอกไฟล์ไปที่ `/roms/tools/`:
   - `NFSU2_Settings.sh`
   - `images/NFSU2_Settings-thumb.png` -> `/roms/tools/images/NFSU2_Settings-thumb.png`
2. (ตัวเลือก) หากมีไฟล์ภาษาไทยที่ถูกต้องตามกฎหมาย สามารถวาง `Thailand.bin` และ
   `LanguageTextures.bin` ไว้ที่ `/roms/tools/nfsu2thai/gamedata/LANGUAGES/`
   เพื่อให้เมนูติดตั้ง/สลับภาษาไทยปรากฏอัตโนมัติ
3. เปิด **NFSU2 Settings** จากเมนู **TOOLS** บนเครื่อง
