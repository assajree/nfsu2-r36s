# คู่มือ Best Practices, แนวทาง และ Do / Don't สำหรับการพัฒนาเกมแข่งรถ (ถอดบทเรียนจาก NFSU2 R36H)

> เอกสารนี้รวบรวมบทเรียนทางวิศวกรรมจริงจากการ optimize และ port เกม **Need for Speed: Underground 2 (Recompiled)** บนเครื่อง **R36H** (`Rockchip RK3326`, `Cortex-A35`, `Mali-G31 MP2`, `640×480`, `OpenGL ES 3.2`) เพื่อนำไปประยุกต์ใช้กับการสร้างเกมแข่งรถใหม่ได้ทั้งบน **Unity / Godot / Unreal / Custom Engine**

---

## 1. Rendering & GPU Optimization

### แนวทางหลัก (Best Practices)
1. **ใช้ Ring-Buffer Bump Allocator สำหรับ Dynamic Geometry**
   - ห้ามใช้ `D3DLOCK_DISCARD` / `glBufferData(NULL)` หรือ `glBufferSubData` บ่อยๆ ต่อเฟรมสำหรับควัน, เส้น skidmark, HUD หรือ billboard quad เพราะจะทำให้ driver ต้อง orphan buffer ซ้ำๆ และ stall pipeline
   - ให้จอง buffer เดียวแบบ `GL_STREAM_DRAW` (เช่น 256 KB–1 MB) แล้ว map แบบ `GL_MAP_WRITE_BIT | GL_MAP_UNSYNCHRONIZED_BIT` เลื่อน cursor แบบ align (64 bytes) และ bypass static VAO cache สำหรับ buffer ประเภทนี้
   - **กรณีศึกษาจริง (R36H):** ลด `orphan` จาก **`82–100/f → 0/f`** และลดเวลา wait ของ render bridge จาก **`6–16 ms → 0.30–0.52 ms`** (FPS กระโดดจาก `12.9–23.0` → **`28.4–30.0 FPS`**)

2. **Sort & Merge Draw Calls ก่อนส่งให้ GPU (Batching)**
   - การ flush ทุกครั้งที่ state เดิมวนกลับมาโดยไม่ sort ทำให้ draw calls พุ่งสูงเกินจำเป็น แม้จำนวน `(texture, shader/fx)` ไม่ซ้ำจะน้อยมาก
   - ให้ sort quad/particle แบบ stable ตาม `(shader/fx, texture)` แล้วรวมเป็น batch เดียวต่อ state
   - **กรณีศึกษาจริง (R36H):** ที่ปริมาณควัน ~`127–129 quads/f`, การเปลี่ยนจาก passthrough (`BATCH=0`) เป็น Sort+Merge (`BATCH=2`) ลด `flushes` จาก **`28.7 → 1.0/f`**, `dyn VB` จาก **`30 → 2`**, และ `draws` จาก **`908 → 470`** → **`16.7 → 29.9 FPS` (+13.2 FPS)**

3. **ควบคุม Alpha Overdraw ของควันและเอฟเฟกต์เต็มหน้ากล้อง**
   - บน Mobile/Handheld GPU (โดยเฉพาะ TBDR อย่าง Mali/Adreno) ควันโปร่งใสหลายชั้นซ้อนกันหลังรถกิน fillrate หนักที่สุดในช่วงออกตัว/ดริฟต์
   - มี 2 กลยุทธ์ที่เลือกใช้หรือสลับเป็น preset ได้:
     - **Near-camera culling:** ตัด quad ที่อยู่ใกล้กล้องมากเกินไป (เช่น `1.5 m` — ระวังอย่าตั้งสูงเกิน `3.0 m` ไม่งั้นควันยางล้อหลังตอนออกตัวจะหายหมด)
     - **Alpha-test / Opaque retro smoke (`opaque_ps1`):** ปิด `GL_BLEND`, เปิด `ZWRITE=1` และใช้ `alphaTest` เฉพาะ pass ควันแบบ `INVSRCALPHA` เพื่อไม่ให้กระทบ nitro/sparks ที่เป็น additive โดยต้องจูนค่า `alphaRef` ให้ตรงช่วง alpha จริงของ texture (เช่นควัน NFSU2 มี alpha อยู่ราว `25–115/255` จึงใช้ `ref=40` ไม่ใช่ `128`)

4. **ผูก Fog เข้ากับ Draw Distance & Building LOD**
   - ใช้ระยะตัดโมเดล/ฉาก (`effDist`) เป็นตัวกำหนดทั้งระยะ Fog fade-in (เช่น `0.60 × effDist`) และระยะสลับ LOD ของอาคาร เพื่อไม่ให้เห็นตึกเด้ง (pop-in) และลดการคำนวณระยะทางซ้ำโดย reuse `d2` จากการคัด frustum
   - **Horizon gap fix:** ตั้งสี `Clear()` ของ backbuffer ให้ตรงกับ `FogColor` ปัจจุบัน แทนสีดำ `#000000` เพื่อไม่ให้เห็นเงาดำคมๆ ทะลุผ่านช่องว่างที่ฉากถูก cull ออก

5. **ลดภาระ Reflection / Shadow Pass และ Exempt 2D/UI จากการลดความละเอียด Texture**
   - ทำ **Cubemap / Planar Reflection throttling** (เช่น อัปเดตครึ่งเฟรม หรือใช้ static cubemap บน preset ต่ำ)
   - เมื่อเปิดโหมดลด mipmap / `GL_TEXTURE_BASE_LEVEL` (เช่น Potato mode) **ต้องยกเว้น**:
     - UI / 2D / Minimap / World Map (เช็กทั้ง `hasPositionT`, inline draw และ `!ZENABLE`)
     - Alpha-tested foliage (ไม่งั้นต้นไม้จะกลายเป็นแผ่นสี่เหลี่ยมดำ)
     - Projective texture stages (`D3DTSS_TEXTURETRANSFORMFLAGS & D3DTTFF_PROJECTED` เช่น ลำแสงไฟหน้าและเงาสะท้อนถนน)

| Do | Don't |
| :--- | :--- |
| ใช้ Ring-buffer (`GL_MAP_UNSYNCHRONIZED_BIT`) สำหรับ dynamic VB | เรียก `glBufferData(NULL)` / `glBufferSubData` 30–100 ครั้งต่อเฟรม |
| Sort+Merge quad ตาม `(fx, tex)` ก่อนส่ง GPU | ปล่อยให้ batcher flush ซ้ำด้วย state เดิมหลายสิบครั้งต่อเฟรม |
| ใช้ `FogColor` เป็น `Clear()` color เมื่อเปิด distance culling | ปล่อย `Clear()` เป็นสีดำ `#000000` บนฉากที่มี distance cull |
| ยกเว้น UI, alpha-test foliage และ projective texture จาก mip clamp | Clamp texture ทั้งหมดเท่ากันหมดจนแผนที่/ไฟหน้า/ต้นไม้พัง |
| คง flush ตาม lifecycle ปกติของ render pipeline | ย้ายการ flush ข้าม `EndScene` / `SetRenderTarget` โดยไม่ verify path จริง |

---

## 2. Particle & VFX System

### แนวทางหลัก (Best Practices)
1. **แยกช่องทางวาด Particle ออกจาก World UI / Race Icons ตั้งแต่ต้น**
   - อย่าใช้ billboard batcher และ cap เดียวกันสำหรับทั้งควันล้อ และ icon สนามแข่ง/วงด้านล่างบนถนนที่ลอยอยู่ในโลก 3 มิติ
   - ถ้าจำเป็นต้องใช้ batcher เดียวกัน **ต้องติด tag ประเภท (`kind = Smoke | Spark | Nitro | WorldIcon | UI`)** เพื่อให้ระบบลดคุณภาพ/จำกัดจำนวน (`MAX_QUADS`) ตัดเฉพาะควันได้โดยไม่ทำให้ icon สนามหาย

2. **เก็บ Ownership (`ownerCarId` / `driverClass`) ไว้ใน Emitter Struct ตั้งแต่สร้าง**
   - ออกแบบ `Emitter` ให้มี `ownerEntity` และ `emitterCategory` (`Player`, `AI_Racer`, `Traffic`, `World_AlwaysOn`) ชัดเจนตั้งแต่ day 1
   - ประโยชน์: ปิด/ลด particle ของบอทได้ 100% แม้รถบอทจะเบียดติดข้างรถผู้เล่น 0 cm โดยไม่ต้องพึ่ง heuristic ระยะทาง
   - *กรณีศึกษาจริง (R36H):* เมื่อไม่มี owner pointer ใน emitter ของ NFSU2 (`sub_00491E10`), ต้องแก้ด้วย 3 ชั้น:
     1. Wrap เฉพาะ caller ล้อรถ (`sub_0061F880`) เพื่อไม่แตะ world emitter (`sub_00492DD0`)
     2. ตรวจ `alwaysOn` ก่อนคัดกรอง AI เสมอ
     3. ใช้ **Voronoi Nearest-Car Test (`bd2 < d2`)** เทียบกับรถบอททุกคัน (`g_botTrack[]`) แทนการใช้รัศมีวงกลม `3.0 m` เพียงอย่างเดียว

3. **แยก "Quality Preset" ออกจาก "Visual Style Preset" (Orthogonal Config)**
   - แยกแกนคุณภาพ/ความหนาแน่น (`off | low | medium | high | full`) ออกจากแกนสไตล์การแสดงผล (`soft | dense | opaque_ps1`)
   - ทำให้ผู้เล่นเลือกปรับประสิทธิภาพและหน้าตาควันได้อิสระ ไม่ทับค่ากันไปมา

4. **ระวัง Range ของสี/Alpha และความหมายของ Offset ใน Struct**
   - เขียน unit/doc ชัดเจนว่า alpha อยู่ในช่วง `0.0–1.0` หรือ `0.0–255.0` (กรณีศึกษาจริง: การ clamp `[q+0x2C]` เป็น `1.0f` ทั้งที่เกมเก็บเป็น `0..255` ทำให้ควันและ icon สนามหายหมดเพราะ alpha เหลือ `1/255`)
   - เช็กเสมอว่า field ใน transform/emitter คือ **World Position** (`+0x70..0x78`) หรือ **Velocity** (`+0x80..0x88`) ก่อนเอาไปคำนวณระยะทาง

| Do | Don't |
| :--- | :--- |
| แยก `WorldIcon`/`UI` ออกจาก `Smoke` ก่อนทำ quota/cap | Cap `MAX_QUADS` รวมทุกอย่างจน icon สนามและวงบนถนนหาย |
| เก็บ `ownerCarId` / `driverClass` ไว้ใน Emitter โดยตรง | เดาว่า emitter เป็นของรถคันไหนจากรัศมีทรงกลมอย่างเดียว |
| ตั้ง `near_cull` แถว `1.5 m` เพื่อกันควันเต็มหน้ากล้อง | ตั้ง `near_cull >= 3.0 m` จนควันเบิร์นยางตอนออกตัวหายหมด |
| ตรวจค่า alpha range จริงของ texture ก่อนตั้ง `alphaRef` | ตั้ง `alphaRef = 128` แบบเดาสุ่มกับ texture ที่มี alpha สูงสุด ~115 |
| แยก Preset คุณภาพ ออกจาก Preset สไตล์ควัน | ผูกค่า `MAX_QUADS` เข้าไปใน Style Preset |

---

## 3. Car LOD, AI & Traffic Architecture

### แนวทางหลัก (Best Practices)
1. **ใช้ Pixel-Size / Screen-Coverage LOD แทนการตัดด้วย Index ของชิ้นส่วน**
   - อย่าซ่อนโมเดลรถด้วยการข้าม array index `idx >= N` เพราะรถแต่ละคันมีลำดับชิ้นส่วนไม่เหมือนกัน (บางคัน `idx=0` คือโครงใน/กันชน ส่วนล้ออยู่ที่ `idx=8..13`)
   - ให้ควบคุมผ่าน **Projected Pixel Size (`GetPixelSize`)** โดยคง `pixelSize == 0` (behind-camera / frustum culling) ของตัวเกมไว้ครบ เพื่อบังคับให้รถ AI ใช้ low-poly mesh ของตัวเองที่มี **4 ล้อครบทุกมุม**
   - **กรณีศึกษาจริง (R36H, 60 FPS cap, URL Race 1+5 AI):**
     - `Full / Full`: `40.1–41.7 FPS` (`445–453` draws/f)
     - `15px / 15px`: **`47.4–49.6 FPS`** (`313–331` draws/f, **+7.5–8.5 FPS**)

2. **แยก Rendering Budget ของ Player, AI Racers และ Traffic ชัดเจน**
   - **Player Car:** คงความละเอียดเต็มที่ (Body, Shadow, EnvMap, Lighting, Vinyls) เป็นค่าเริ่มต้น และเปิด option ให้ลดชั่วคราวได้ถ้าจำเป็น (เช่น hotkey `Select + X`)
   - **AI Racers:** ลด LOD (`15–30px`) และปิด effects ที่มองไม่เห็นเมื่อรถอยู่ไกล (Shadow, EnvMap, Lighting, Headlights)
   - **Traffic:** ใช้โมเดลเรียบง่าย (ตัวถัง + 4 ล้อครบ = 6 models) และ **อย่าพึ่งการแชร์ asset ระหว่าง Traffic กับ AI Racers** เพราะในสนามปิด (closed-track race) เกมอาจไม่โหลด asset traffic เข้า RAM เลย

3. **ออกแบบ Dynamic Crowd / Start Grid LOD**
   - ช่วงออกตัว (Start Grid) คือจุดที่หนักที่สุดเพราะรถทุกคันรวมกันหน้ากล้อง + ควันเบิร์นยาง
   - ควรมีระบบปรับ `AI_LOD_PX` ลงอัตโนมัติเมื่อจำนวนรถ AI ในกล้อง `>= 3` คัน หรือในช่วง 3–5 วินาทีแรกของการแข่ง แล้วค่อยคลายกลับเมื่อรถกระจายตัว

4. **แยก Physics Tick Rate ออกจาก Render Frame Rate และระวัง Physics Instability**
   - สามารถลด tick rate ของ physics / AI controller สำหรับรถที่อยู่ไกลเกินระยะที่กำหนด (เช่น `> 100 m` อัปเดต 1/2 หรือ 1/4 เฟรม)
   - ต้องใช้ **fixed timestep** ที่เสถียรเสมอ — บน NFSU2 การเปิด `60 FPS cap` โดยไม่ได้ออกแบบ physics ให้รองรับจะทำให้เกิดอาการรถ AI พุ่งลอย (rocket glitch) ได้บ้าง จึงควรคง `30 FPS` เป็นค่าเล่นจริงบนเครื่องสเปกต่ำ

| Do | Don't |
| :--- | :--- |
| ใช้ `GetPixelSize` / Screen-coverage LOD เพื่อรักษา 4 ล้อครบ | ข้าม render ชิ้นส่วนรถด้วย `modelIndex >= N` แบบตายตัว |
| คง `pixelSize == 0` (frustum culling ด้านหลังกล้อง) เสมอ | Override `pixelSize` ทับโดยไม่เช็กกรณี `<= 0` |
| แยก budget: Player > AI Racer > Traffic | ลด detail รถผู้เล่นเท่ากับ AI จนภาพรวมเกมดูแย่ |
| ออกแบบ physics เป็น fixed timestep อิสระจาก FPS | ปล่อย physics แปรผันตรงกับ render frame rate |

---

## 4. Input, Localization, UI & Cutscenes

### แนวทางหลัก (Best Practices)
1. **แยก Context การบังคับ `Menu Mode` vs `Driving Mode` ชัดเจน**
   - ปุ่มเดียวกันบนจอยควรทำงานคนละอย่างตามบริบท (เช่น ในหน้า World Map ปุ่มบน `X` เปิด GPS, ในฉากขับรถเปลี่ยนมุมกล้อง)
   - อย่า hardcode mapping จาก hardware index แบบเดา — ตรวจสอบลำดับ evdev/keycode จริงของ controller (เช่น บน R36H `BTN_NORTH` = `b2` (X ด้านบน), `BTN_WEST` = `b3` (Y ด้านซ้าย))

2. **รองรับภาษาไทยตั้งแต่สถาปัตยกรรม Font**
   - เตรียม font atlas ที่รองรับช่วง Unicode `U+0E01..U+0E5B` พร้อม metric **zero / negative advance width** สำหรับสระบน-ล่างและวรรณยุกต์ และเผื่อ line height/clip box ด้านบน-ล่างไม่ให้ไม้เอก/ไม้โท/สระอุ/สระอูถูกตัด
   - เตรียม fallback สำหรับ **On-screen Virtual Keyboard** ในหน้ากรอกชื่อผู้เล่น/โปรไฟล์ (หรือรับ ASCII/English ปลอดภัยเมื่อไม่มี Thai IME บน handheld)

3. **Cutscene / FMV Frame Pacing**
   - ตรวจสอบ native frame rate ของไฟล์วิดีโอ (เช่น `.vp6` ของ NFSU2 คือ `25 FPS`) เพื่อไม่สับสนอาการ stutter ทุก 6 เฟรมบน `30 FPS cap` (`25/30` sync cadence) ว่าเป็นบั๊ก GPU
   - แยก timer ของ video decoder ออกจาก host render `frameLimit` (เช่น บน NFSU2 การส่ง `20 FPS` เข้า video mode frame time ทำให้ VP6 substep crash — ต้อง clamp เป็น `>= 30` เสมอ)

| Do | Don't |
| :--- | :--- |
| แยก Action Map ระหว่าง `Menu`, `WorldMap` และ `Driving` | ใช้ input binding ก้อนเดียวแล้วสลับเงื่อนไขกระจายทั่วโค้ด |
| เผื่อ vertical padding และ zero/negative advance สำหรับภาษาไทย | ตัด clip box ของ text พอดีความสูงตัวอักษร Latin |
| แยก `videoTimer` ออกจาก `renderFrameLimit` | ส่งค่า FPS cap ต่ำๆ (เช่น `20`) ไปคุม VP6/video substep |
| อ่าน A/B confirm button จาก frontend config ของเครื่อง | Hardcode ว่า A=OK, B=Cancel ตายตัวทุกแพลตฟอร์ม |

---

## 5. Tooling, Config & Profiling Workflow

### แนวทางหลัก (Best Practices)
1. **ออกแบบให้ Tuning ผ่าน Config / Env Var ได้โดยไม่ต้อง Rebuild**
   - ค่าที่ต้องจูนบ่อย (เช่น `PARTICLES_PRESET`, `STYLE`, `ALPHA`, `NEAR_CULL`, `AI_LOD_PX`, `VBO_STREAM`, `FPS`) ควรอ่านจากไฟล์ config / env var เสมอ เพื่อแยก **code iteration** ออกจาก **tuning iteration**
   - เก็บ preset/default และ config UI ให้ sync กันเป็น **single source of truth** (ไม่ให้ launcher, config file และ TUI มีค่าไม่ตรงกัน)

2. **สร้าง Diagnostic Flags แบบเปิด/ปิดได้ใน Runtime**
   - **Stats summary** ทุก N เฟรม (เช่น `avg/f`: `calls`, `kept`, `skip_*`, `flushes`, `dyn VB`, `orphan`, `bridge wait`, `FPS`)
   - **Single-frame trace (`TRACE_FRAME=<N>`)** สำหรับส่อง `fog`, `color`, `shader`, `draw flags` ของทุก draw call ในเฟรมที่มีบั๊ก
   - **Shader dump (`DUMP_SHADERS=1`)** เพื่อดู GLSL จริงที่ compile แล้วก่อนเดาแก้ shader
   - **Bit-exact / Write-log verification mode** เมื่อ port ฟังก์ชันสำคัญ (เช่น math/culling/setup) จากโค้ดเดิมมาเป็น native C หรือ SIMD

3. **ใช้ Fast Incremental Build & Atomic Deploy**
   - แยกส่วน runtime ออกจากส่วน asset/generated code เพื่อให้ relink เร็ว (~20–50 วินาที แทน rebuild ทั้งโปรเจกต์)
   - Deploy ลงเครื่องจริงแบบ atomic (`upload .new` → `chmod` → `mv -f`) เพื่อไม่ให้ติด `ETXTBSY` และบีบอัดผ่าน pipe (`gzip -1 -c | ssh gunzip`) เพื่อลดเวลาส่งผ่าน Wi-Fi

4. **วัดผลก่อนแก้ และลบ Debug Flags หลังวัดเสร็จ**
   - เก็บ **Baseline** จากฉากเดียวกัน/เฟรมใกล้เคียงกันก่อนเสมอ และวัด A/B ทีละตัวแปร (เช่น วัดบน `60 FPS cap` เพื่อเห็น headroom จริง แล้วค่อยสรุปค่าสำหรับ `30 FPS cap`)
   - ลบ flag debug ชั่วคราวออกจาก config ทันทีหลังเก็บ log เสร็จ เพื่อไม่ให้ overhead ของ `printf` ทำให้ FPS ใช้งานจริงตก

| Do | Don't |
| :--- | :--- |
| ใช้ config/env var สำหรับทุกค่าที่ต้องจูน A/B | Hardcode ค่าตัวเลขแล้ว rebuild ทุกครั้งที่ปรับ preset |
| ดู runtime caps/logs จริงจาก GPU driver ก่อนสรุป | เชื่อแค่ `strings libmali.so` ว่า driver รองรับ extension นั้น |
| เปิด `TRACE_FRAME` / `DUMP_SHADERS` / `LOG` ชั่วคราวแล้วลบออก | เดาแก้ภาพเพี้ยนโดยไม่เคยดู shader หรือ draw state จริง |
| แจ้ง `avg/f` ของ `orphan`, `flushes`, `draws` คู่กับ `FPS` | ดูแต่ค่า FPS เฉลี่ยโดยไม่รู้ว่าคอขวดอยู่ที่ CPU, bridge หรือ GPU |
| Deploy แบบ atomic (`.new` → `mv -f`) | เขียนทับ binary ที่กำลังรันอยู่ตรงๆ |

---

## 6. สรุป Quick Reference: ค่าตัวเลขที่พิสูจน์แล้วบน R36H (`Mali-G31 MP2`)

| เทคนิค | ก่อนแก้ | หลังแก้ | ผลลัพธ์ |
| :--- | :--- | :--- | :--- |
| Dynamic VBO Ring Buffer (`VBO_STREAM=2`) | `orphan=82–100/f`, bridge `6–16 ms` | `orphan=0/f`, bridge `0.30–0.52 ms` | **`12.9–23.0 → 28.4–30.0 FPS`** |
| Quad Batcher Sort+Merge (`BATCH=2`) | `flushes=28.7`, `dyn VB=30`, `draws=908` | `flushes=1.0`, `dyn VB=2`, `draws=470` | **`16.7 → 29.9 FPS` (+13.2 FPS)** |
| AI Car Pixel-Size LOD (`15px`, 60 FPS cap) | `445–453` draws/f (`40.1–41.7 FPS`) | `313–331` draws/f (`47.4–49.6 FPS`) | **+7.5–8.5 FPS (4 ล้อครบ)** |
| Bot Wheel Particle Culling (Voronoi + `sub_0061F880`) | รัศมีวงกลมตัด icon/ผู้เล่น หรือบอทข้างๆ หลุด | `d2=0.8–5.4` เก็บครบ, `d2=22.9–152` + บอทข้างๆ ตัดครบ | **Icon/วงบนถนน & ผู้เล่นปกติ 100%** |
