# گزارش مرحلهٔ ۱ — بررسی پروژهٔ کلون‌شدهٔ Exploding Kittens برای ساخت نسخهٔ Godot

- تاریخ: 2026-12-25
- سورس بررسی‌شده: `~/workspace/exploding-kittens/source` — کامیت `0af5be3`
  («fix: free ghost seats / remove players who leave a running game / rejoin own seat»)
- روش: فقط خواندن کد و دارایی‌ها؛ سرور/بیلد اجرا نشد.
- خروجی ماشینی قواعد: `rules-extract.json` (کنار همین گزارش) — برای سازندهٔ موتور بازی.
- همهٔ ادعاهای قواعدی این گزارش از خود سورس استخراج شده‌اند و مسیر فایلشان ذکر شده؛ هیچ قانونی از بیرون اضافه نشده. هرجا رفتار پیاده‌سازی با ظاهر/متن داخل ریپو ناسازگار است، صریحاً به‌عنوان «ناسازگاری سورس» علامت خورده.

## خلاصهٔ اجرایی

- پروژه یک نسخهٔ وبِ چندنفرهٔ فن‌ساخته (fanmade) از بازی رومیزی Exploding Kittens است:
  فرانت React + موتور boardgame.io + سرور Node (README.md: «fanmade… for educational purposes only»).
- منطق خالص بازی در `src/common/` است (۵۳ فایل) و به‌خوبی از UI و سرور جداست؛ برای Godot
  فقط همین بخش لازم است و بقیه (React، لابی، چت، سوکت، سرور) دور ریخته می‌شود.
- ۹ نوع کارت، بازی ۲ تا ۵ نفره، دستهٔ پایهٔ ۴۵ کارتی، دست شروع ۸ کارت (۷ + ۱ Defuse).
- **صدا/موسیقی: هیچ فایل صوتی در ریپو وجود ندارد** (نه mp3/wav/ogg، نه کد پخش صدا).
- گرافیک: ۴۲ تصویر کارت + ۱ favicon؛ ولی این‌ها **اسکن/عکس کارت‌های رسمی بازی** هستند
  (روی خود کارت‌ها «ORIGINAL EDITION» و «PARTY PACK» دیده می‌شود) و لایسنس MIT ریپو
  آن‌ها را پوشش نمی‌دهد — مهم‌ترین پرچم حقوقی گزارش (بخش ۸).
- دو باگ/ناسازگاری در ساخت دسته: کارت Nope فقط ۴ تا در دسته است ولی ۵ تصویر دارد؛
  کارت‌های گربه ۲۰ تا هستند اما فقط ۴ گونه × ۵ نسخه، و گونهٔ پنجم (تصویر `cat_card/4.png`)
  هرگز پخش نمی‌شود.

---

## ۱. ساختار کامل ریپو

```text
source/
├── AGENTS.md               راهنمای معماری برای ایجنت‌ها/توسعه‌دهنده
├── Dockerfile              ایمیج Node 24؛ سرور، کلاینت بیلدشده را هم سرو می‌کند
├── LICENSE                 MIT، © 2025 Dominik
├── README.md               معرفی، نصب، اجرا (کلاینت 5173، سرور 51399)
├── eslint.config.mjs / tsconfig.json / vite.config.mts
├── index.html              ورودی وب (عنوان: Exploding Kittens Game)
├── package.json / package-lock.json
├── .env.example / .dockerignore / .gitignore / .gitattributes
├── .github/                dependabot + workflow دیپلوی (تست + انتشار ایمیج GHCR)
├── public/
│   ├── favicon.png         225×225
│   ├── imprint.html / privacy.html / legal.css   صفحات حقوقی سایت
│   └── assets/cards/       ۴۲ تصویر کارت در ۱۰ پوشه (بخش ۶)
└── src/                    ۱۴۰ فایل
    ├── boardgame.d.ts      تایپ‌های کمکی boardgame.io
    ├── vite-env.d.ts
    ├── common/             ★ منطق مشترک بازی (۵۳ فایل) — بخش ۲
    ├── client/             فرانت React (۷۹ فایل) — برای Godot دور ریخته می‌شود
    └── server/             سرور boardgame.io (۶ فایل) — دور ریخته می‌شود
```

### ۱.۱ کلاینت (`src/client/`) — فقط مرجع UX، نه انتقال کد

- `components/board/` میز بازی: بازیکن‌ها، دست کارت، دستهٔ کشیدن/دورریز، نشان نوبت،
  پنل وضعیت، پنل دیباگ و اوورلی‌ها (مرگ، Defuse، دیدن آینده، انتخاب بازیکن، برنده، لابی).
- `components/lobby/` ساخت/پیوستن به مسابقه، لیست مچ‌ها، پروفایل، نام بازیکن.
- `components/chat/` چت داخل بازی؛ `components/rulebook/Rulebook.tsx` متن قوانین داخل بازی
  (منبع دوم قواعد در این گزارش)؛ `components/animations/` انیمیشن حرکت کارت‌ها.
- `context/` چهار کانتکست React (بازی، انیمیشن، جزئیات مچ، ریسپانسیو).
- `entities/game-client.ts` کلاس `TheGameClient`: واسط UI با حرکات بازی + نگاشت تصویر کارت
  (`/assets/cards/{name}/{index}.png`).
- `utils/` پیش‌بارگذاری تصاویر (`preloadImages.ts`)، چیدمان بازیکن‌ها دور میز، ذخیرهٔ صندلی.
- `config.ts` آدرس سرور (پورت 51399)؛ `main.tsx` ایمپورت فونت‌ها؛ `index.css` پالت رنگ و فونت.

### ۱.۲ سرور (`src/server/`) — کامل دور ریخته می‌شود

- `server.ts` سرور boardgame.io + سرو استاتیک کلاینت با koa-static، فیلتر مچ‌های خالی از لابی.
- `cleanup.ts` پاک‌سازی دوره‌ای: آزادکردن صندلی لابی بعد از ۳۰ ثانیه غیبت، حذف بازیکن
  ترک‌کننده از بازی در حال اجرا بعد از ۶۰ ثانیه، حذف مچ خالی بعد از ۵ دقیقه.
- `player-removal.ts` حذف اجباری بازیکن با سکرت سرور (حرکت `removePlayer`).
- `__tests__/` تست راه‌اندازی سرور و cleanup.

---

## ۲. فایل‌های منطق (`src/common/`) و معماری

الگوی معماری (طبق `AGENTS.md` خود ریپو): **Model**های ساده و JSON-پذیر (حالت خام boardgame.io)
از **Entity**های شیءگرا جدا هستند؛ حرکت‌ها (moves) با یک HOC به نام `inGame` روی کلاس
`TheGame` اجرا می‌شوند.

| بخش | فایل‌ها | نقش |
|---|---|---|
| تعریف بازی | `exploding-kittens.ts` | فازها (lobby/play/gameOver)، استیج‌ها، ثبت حرکت‌ها، `playerView` (مخفی‌سازی کارت‌ها)، شرط پایان و تعیین برنده |
| ثابت‌ها | `constants/cards.ts`, `phases.ts`, `stages.ts`, `piles.ts` | نام ۹ کارت، ۳ فاز، ۸ استیج، ۲ دسته (draw/discard) |
| مدل‌ها | `models/*.model.ts` (۸ فایل) | `ICard{id,name,index}`، `IPlayer{hand,handSize,isAlive}`، `IGameState` (دسته‌ها، کارت pending، `turnsRemaining`، برنده، مرده‌ها، صف انیمیشن، قوانین)، `IPendingCardPlay` |
| موجودیت‌ها | `entities/game.ts` (`TheGame`) | ریشهٔ دسترسی: piles، players، turnManager، صف انیمیشن، تولید id کارت |
| | `entities/player.ts` (۲۳۰ خط) | قلب منطق: `playCard`، `draw`، `defuseExplodingKitten`، `eliminate`، `canNope`، دزدی تصادفی |
| | `entities/players.ts` | بازیکن جاری/عمل‌کننده، زنده‌ها، هدف‌های معتبر کارت |
| | `entities/card.ts` + `card-holder.ts` + `pile.ts` + `piles.ts` | کارت و جابه‌جایی‌اش (با رویداد انیمیشن)، نگهدارندهٔ مشترک دست/دسته، منطق کارت pending و حل آن |
| | `entities/card-type.ts` + `card-types/*.ts` (۹ فایل) | رفتار هر کارت: `canBePlayed`، `onPlayed`، `afterPlay`، `isNowCard`، ترتیب مرتب‌سازی دست |
| | `entities/deck-type.ts` + `deck-types/original-deck.ts` | ساخت دستهٔ «Original» (تنها دستهٔ موجود) |
| | `entities/turn-manager.ts` | واسط رویدادهای boardgame.io (endTurn/setStage/…) و شمارندهٔ نوبت‌های باقی‌مانده |
| | `entities/animation-queue.ts` | صف رویدادهای انیمیشن با id شمارنده‌ای و لیست «قابل مشاهده برای چه کسی» |
| حرکت‌ها | `moves/*.ts` (۸ فایل) | `drawCard`، `playCard`/`resolvePendingCard`، `requestCard`/`giveCard` (Favor)، `stealCard`، `defuseExplodingKitten`، `closeFutureView`، `removePlayer`، و `in-game.ts` (HOC + گرفتن خطا) |
| راه‌اندازی | `setup/game-setup.ts`, `setup/player-setup.ts` | حالت اولیه (تایمر pending = ۳۰۰۰ms، قوانین اختیاری)، پخش دست، فیلتر دید هر بازیکن |
| رجیستری | `registries/card-registry.ts`, `deck-registry.ts`, `registry.ts` | ثبت ۹ نوع کارت و دستهٔ Original |
| پلاگین | `plugins/player-plugin.ts` | پلاگین بازیکن boardgame.io + فیلتر دید سفارشی |
| ابزار | `utils/turn-order.ts`, `utils/card-sorting.ts` | ترتیب نوبت/بازیکن زندهٔ بعدی/شمارش نوبت‌های Attack؛ مرتب‌سازی دست |
| تست | `__tests__/game.test.ts`, `remove-player.test.ts` | شروع در لابی، پخش Defuse و ماندن گربه‌ها در دسته، پاس نوبت بعد از کشیدن امن، حذف بازیکن |

### چه چیزی دور ریخته می‌شود و چه چیزی می‌ماند

**دور ریخته می‌شود (بدون معادل در Godot آفلاین):**
- کل `src/server/` (Node، koa، سوکت، cleanup، حذف بازیکن ترک‌کننده) و وابستگی‌هایش.
- کل `src/client/` به‌عنوان کد (React/DOM/CSS)؛ فقط رفتار UX آن مرجع طراحی صحنه‌هاست
  (اوورلی Defuse با اسلایدر عمق، اوورلی دیدن آینده، انتخاب بازیکن، انیمیشن حرکت کارت).
- از `src/common/`: وابستگی به boardgame.io — یعنی `plugins/player-plugin.ts`، تایپ‌های
  `IContext`/پلاگین‌ها، فاز لابی و استیج `waitingForStart`، حرکت `removePlayer`،
  و مکانیزم `playerView` شبکه‌ای (در Godot آفلاین، مخفی‌سازی با «چه چیزی رندر شود» حل می‌شود؛
  ولی منطق دید — بخش ۳.۷ — باید در موتور بماند تا بات‌ها/نمایش درست کار کنند).
- چت، لابی، نام/پروفایل بازیکن، صفحات حقوقی، Dockerfile و workflow دیپلوی.

**منتقل می‌شود (منطق خالص، بازنویسی به GDScript):**
- مدل حالت، ۹ نوع کارت و رفتارشان، ساخت دسته و پخش دست، جریان نوبت و شمارندهٔ Attack،
  پنجرهٔ pending/Nope با تایمر ۳ ثانیه، استیج‌های تعاملی (انتخاب هدف، دادن کارت Favor،
  دیدن آینده، Defuse)، حذف/برد، رویدادهای انیمیشن (به‌صورت سیگنال/رویداد برای UI)،
  مرتب‌سازی دست، قوانین اختیاری openCards/spectatorsSeeCards (در صورت نیاز).

نکتهٔ مهم طراحی: حرکت‌ها در سورس خطا را می‌گیرند و فقط لاگ می‌کنند (`moves/in-game.ts`)؛
حرکت نامعتبر بی‌صدا هیچ کاری نمی‌کند. در Godot بهتر است نتیجهٔ حرکت صریح برگردد
(موفق/نامعتبر + دلیل) تا UI و بات‌ها قابل اتکا باشند — تغییر رفتار آگاهانه، نه قانون بازی.

---

## ۳. قواعد کامل استخراج‌شده از سورس

منابع: `src/common/entities/deck-types/original-deck.ts`، `card-types/*.ts`،
`entities/player.ts`، `exploding-kittens.ts`، `setup/*.ts`، `utils/turn-order.ts` و متن
قوانین داخل بازی در `src/client/components/rulebook/Rulebook.tsx`.

### ۳.۱ بازیکن‌ها و شروع بازی

- تعداد بازیکن در UI ساخت مچ: **۲ تا ۵** (`CreateMatchModal.tsx`)؛ خود منطق هسته
  گارد صریح min/max ندارد.
- ترتیب بازی در شروع فاز play یک‌بار **بر زده (shuffle)** می‌شود (`turn-order.ts`).
- هر بازیکن: **۷ کارت از دستهٔ پایه + ۱ کارت Defuse تضمینی = دست ۸ کارتی**
  (`OriginalDeck.startingHandSize/startingHandForcedCards` + `player-setup.ts: dealHands`).
- هویت هر کارت: `{id یکتا, name نوع کارت, index گونه/تصویر}` (`models/card.model.ts`).
  `index` هم تصویر را انتخاب می‌کند هم برای کارت گربه «هم‌گونه بودن» جفت را تعریف می‌کند.

### ۳.۲ ترکیب دسته

دستهٔ پایه پیش از پخش دست **۴۵ کارت** است (`original-deck.ts: buildBaseDeck`):

| کارت | تعداد در دستهٔ پایه | گونه‌های تصویری استفاده‌شده |
|---|---:|---|
| Attack | ۴ | 0–3 |
| Skip | ۴ | 0–3 |
| Shuffle | ۴ | 0–3 |
| Favor | ۴ | 0–3 |
| Nope | ۴ | 0–3 (تصویر 4 هرگز پخش نمی‌شود ⚠️) |
| See the Future | ۵ | 0–4 |
| Cat Card | ۲۰ | فقط گونه‌های 0–3، هرکدام ۵ نسخه (گونهٔ 4 هرگز پخش نمی‌شود ⚠️) |
| **جمع** | **۴۵** | |

بعد از پخش دست به دستهٔ کشیدن اضافه و دوباره بر زده می‌شود (`addPostDealCards`):
- Defuse اضافه: `min(6 − تعداد بازیکن, 2)` — یعنی مجموع Defuse در بازی حداکثر ۶.
- Exploding Kitten: `تعداد بازیکن − 1` (گونه‌ها چرخه‌ای 0–3).

بر زدن در دو نقطه انجام می‌شود: بعد از ساخت دستهٔ پایه (پیش از پخش) و بعد از افزودن
Defuse/گربه‌های انفجاری (`exploding-kittens.ts` فاز lobby، `onEnd`).
بر زدن با `random.Shuffle` خود boardgame.io است (`card-holder.ts: shuffle`).

| بازیکن | Defuse کل بازی | Defuse اضافه در دسته | گربهٔ انفجاری | دستهٔ کشیدن در شروع | کل کارت‌های بازی |
|---:|---:|---:|---:|---:|---:|
| ۲ | ۴ | ۲ | ۱ | ۳۴ | ۵۰ |
| ۳ | ۵ | ۲ | ۲ | ۲۸ | ۵۲ |
| ۴ | ۶ | ۲ | ۳ | ۲۲ | ۵۴ |
| ۵ | ۶ | ۱ | ۴ | ۱۵ | ۵۵ |

### ۳.۳ کارت‌ها: اثر، شرط بازی، استثنا

| کارت | اثر پیاده‌سازی‌شده | شرط/استثنا | فایل |
|---|---|---|---|
| **Exploding Kitten** | هنگام کشیده‌شدن باید نشان داده شود؛ بدون Defuse بازیکن حذف و همهٔ کارت‌هایش (از جمله گربه) دور ریخته می‌شود | از دست قابل بازی نیست؛ Nope رویش اثر ندارد | `player.ts: draw/eliminate` |
| **Defuse** | فقط هنگام کشیدن گربه: Defuse دور ریخته و گربه مخفیانه در هر جای دستهٔ کشیدن (ایندکس 0 = روی دسته تا انتهای دسته) برگردانده می‌شود؛ سپس نوبت تمام می‌شود | از دست قابل بازی نیست (`canBePlayed=false`)؛ Nope رویش اثر ندارد | `defuse-card.ts`، `player.ts: defuseExplodingKitten` |
| **Attack** | نوبت(های) فعلی بدون کشیدن تمام می‌شود؛ بازیکن زندهٔ بعدی باید **۲ نوبت** بازی کند. اگر قربانی Attack بازی کند، نوبت‌های باقی‌مانده + ۲ به نفر بعدی می‌رسد (انباشت ۲،۴،۶،۸…) | قابل Nope | `attack-card.ts` (`turnsRemaining += 3` + جبران کاهش پایان نوبت) |
| **Skip** | نوبت فعلی بدون کشیدن تمام می‌شود؛ زیر Attack هر Skip فقط ۱ نوبت از نوبت‌های بدهکار را می‌بندد | قابل Nope | `skip-card.ts` |
| **Favor** | بازیکن دیگری (زنده، با حداقل ۱ کارت) مجبور می‌شود ۱ کارت **به انتخاب خودش** از دستش به بازی‌کننده بدهد | اگر هدف معتبری نباشد اصلاً قابل بازی نیست؛ اگر دقیقاً ۱ هدف باشد خودکار انتخاب می‌شود؛ قابل Nope | `favor-card.ts`، `moves/favor-card-move.ts` |
| **Shuffle** | دستهٔ کشیدن بر زده می‌شود | قابل Nope | `shuffle-card.ts` |
| **See the Future** | ۳ کارت روی دستهٔ کشیدن خصوصی دیده می‌شود (اگر دسته کمتر باشد، همان تعداد)؛ ترتیب عوض نمی‌شود؛ بازیکن نما را می‌بندد و نوبتش ادامه دارد | قابل Nope | `see-the-future-card.ts`، `playerView` در `exploding-kittens.ts` |
| **Cat Card** | به‌تنهایی بی‌اثر؛ فقط **جفت هم‌گونه** (index یکسان) بازی می‌شود: هر دو دور ریخته و ۱ کارت **تصادفی** از بازیکن هدف دزدیده می‌شود | بدون جفت یا بدون هدف معتبر قابل بازی نیست؛ ۱ هدف = انتخاب خودکار؛ قابل Nope (هر دو کارت جفت از دست می‌روند) | `cat-card.ts`، `moves/steal-card-move.ts` |
| **Nope** | کارت «الان» (now-card): خارج از نوبت، در پنجرهٔ pending، اثر کارت در حال بازی را خنثی می‌کند؛ Nope روی Nope اثر را برمی‌گرداند؛ هر Nope تایمر پنجره را از نو شروع می‌کند؛ کارت‌های Nope‌شده در دورریز می‌مانند | بدون کارت pending یا بعد از انقضای پنجره قابل بازی نیست؛ بازیکن نمی‌تواند کارت Nope‌نشدهٔ خودش را Nope کند و نمی‌تواند بلافاصله بعد از Nope خودش دوباره Nope کند؛ اما بعد از Nope دیگران می‌تواند دوباره Nope کند | `nope-card.ts`، `player.ts: canNope` |

ترتیب مرتب‌سازی دست در UI: گربهٔ انفجاری 0، Attack ‏1، Skip ‏2، Favor ‏3، Shuffle ‏4،
See the Future ‏5، Cat ‏6، Nope ‏99، Defuse ‏100 (`sortOrder` هر کارت + `utils/card-sorting.ts`).

### ۳.۴ کمبوها

- **تنها کمبوی پیاده‌سازی‌شده: جفت کارت گربهٔ هم‌گونه** ← دزدی ۱ کارت تصادفی (بخش ۳.۳).
- در سورس **هیچ** کمبوی دیگری نیست: نه سه‌تایی هم‌نام برای گرفتن کارت نام‌برده،
  نه پنج کارت متفاوت برای برداشتن از دورریز. متن Rulebook داخل بازی هم فقط جفت گربه را می‌گوید.
  (این‌که نسخهٔ رومیزی چه کمبوهایی دارد از این ریپو قابل استناد نیست و طبق دستور، قانونی
  از بیرون اضافه نشده؛ اگر قرار است کمبوها اضافه شوند، تصمیم جداگانهٔ طراحی است.)

### ۳.۵ جریان نوبت و پنجرهٔ Nope (pending)

فازها: `lobby → play → gameOver`. استیج‌های تعاملی فاز play:
`viewingFuture`، `choosePlayerToStealFrom`، `choosePlayerToRequestFrom`،
`chooseCardToGive`، `defuseExplodingKitten`، `respondWithNowCard`، `awaitingNowCards`
(`constants/stages.ts`).

1. بازیکن جاری می‌تواند **هیچ کارتی یا هر تعداد کارت** بازی کند (Rulebook + نبود سقف در منطق)؛
   سقف/کف اندازهٔ دست هم وجود ندارد.
2. هر کارت غیر-Nope اول به دورریز می‌رود (برای جفت گربه، کارت دوم هم همان لحظه دور ریخته
   می‌شود)، بعد وارد حالت **pending** با پنجرهٔ **۳۰۰۰ میلی‌ثانیه**
   (`setup/game-setup.ts: pendingTimerMs`) می‌شود؛ اثرش فقط بعد از انقضای پنجره اعمال می‌شود
   (`player.ts: playCard`، `piles.ts: resolvePendingCard`؛ تایمر سمت کلاینت در `Board.tsx`).
3. در پنجرهٔ pending فقط کارت‌های now (یعنی Nope) قابل بازی‌اند؛ بازی هر کارت دیگر بسته است
   (`piles.ts: canCardBePlayed`). Nope وضعیت `isNoped` را برعکس و تایمر را ریست می‌کند.
4. نوبت با **کشیدن کارت روی دسته** تمام می‌شود (روی دسته = ایندکس 0؛ `card-holder.ts: drawCard`
   با `shift`). کشیدن امن ← نوبت به بازیکن زندهٔ بعدی (یا همان بازیکن اگر نوبت بدهکار دارد).
5. شمارندهٔ `turnsRemaining` از ۱ شروع می‌شود؛ در پایان هر نوبت یکی کم می‌شود و تا وقتی
   بزرگ‌تر از ۱ است همان بازیکن دوباره بازی می‌کند؛ وقتی تمام شد به ۱ برمی‌گردد
   (`exploding-kittens.ts: turn.onEnd` + `utils/turn-order.ts: next`).
   Attack با `+3` و پاس اجباری به نفر بعدی، بدهی ۲ نوبت (یا انباشته) می‌سازد.

### ۳.۶ گربهٔ انفجاری، Defuse، حذف و برد

- کشیدن گربه: کارت به دست بازیکن می‌آید و **برای همه قابل مشاهده** است؛ کارت امن فقط برای
  کشنده دیده می‌شود (`player.ts: draw`، `visibleTo`).
- اگر Defuse نداشته باشد: **حذف** — `isAlive=false`، ثبت در `deadPlayers`، کل دست به دورریز،
  و اگر بازیکن جاری بوده نوبت پاس می‌شود (`player.ts: eliminate`).
- اگر Defuse داشته باشد: استیج `defuseExplodingKitten`؛ بازیکن جای برگرداندن گربه را
  مخفیانه انتخاب می‌کند (UI سورس: اسلایدر عمق با مقدار اولیهٔ تصادفی بین ۲۵٪ تا ۷۵٪ دسته،
  `DefuseOverlay.tsx`)؛ Defuse دور ریخته، گربه در ایندکس انتخابی درج و نوبت تمام می‌شود.
- **برد:** آخرین بازیکن زنده برنده است؛ وقتی دقیقاً ۱ بازیکن زنده بماند فاز play تمام،
  برنده ثبت و فاز `gameOver` می‌شود (`exploding-kittens.ts: endIf/onEnd`).
- Undo غیرفعال است (`disableUndo: true`).

### ۳.۷ دید و اطلاعات مخفی

- دست هر بازیکن برای خودش کامل دیده می‌شود؛ برای حریف‌ها فقط گربه‌های انفجاریِ داخل دستشان
  (مثلاً هنگام Defuse) آشکار است و بقیه پنهان؛ اندازهٔ دست همه عمومی است
  (`setup/player-setup.ts: filterPlayerView`).
- محتوای دستهٔ کشیدن پنهان است، جز ۳ کارت بالا برای بینندهٔ See the Future.
- دورریز عمومی است و کارت روی آن نشان داده می‌شود.
- قوانین اختیاری هنگام ساخت مچ (پیش‌فرض خاموش): `openCards` همه دست هم را می‌بینند؛
  `spectatorsSeeCards` تماشاچی/بازیکن مرده دست‌ها را می‌بینند (`game-setup.ts`، `CreateMatchModal.tsx`).
- رویدادهای انیمیشن لیست «قابل مشاهده برای» دارند؛ کارتِ حرکتِ خصوصی برای بقیه `null` می‌شود
  (`exploding-kittens.ts: playerView`، `entities/animation-queue.ts`؛ مدت هر انیمیشن ۵۰۰ms،
  کارت دوم جفت گربه با تأخیر ۱۵۰ms).

### ۳.۸ استثناها و حالت‌های لبه‌ای در سورس

- Defuse وقتی دستهٔ کشیدن خالی شده: گربه خودکار در ایندکس 0 برگردانده و نوبت تمام می‌شود،
  بدون پرسش از بازیکن (`player.ts: draw`).
- ایندکس درج نامعتبر Defuse (کمتر از 0 یا بیشتر از اندازهٔ دسته) خطا می‌اندازد؛ نبودن
  Defuse/گربه در لحظهٔ Defuse به‌عنوان fallback بازیکن را حذف می‌کند.
- هدف Favor/دزدی باید زنده و دارای حداقل ۱ کارت باشد (`players.ts: validateTarget`)؛
  دزدی جفت گربه تصادفی است (`stealRandomCardFrom` با `random.Number`).
- کشیدن از دستهٔ خالی بازیکن را حذف می‌کند (`player.ts: draw`) — در جریان عادی نباید رخ دهد،
  چون گربه‌ها بازی را زودتر تمام می‌کنند؛ در Godot به‌عنوان گارد نگه داشته شود.
- بازیکنی که بازی در حال اجرا را ترک کند، سمت سرور حذف می‌شود (کارت pending او لغو و
  استیج دادن Favor پاک می‌شود؛ `moves/remove-player-move.ts` + `server/cleanup.ts`).
  در نسخهٔ آفلاین Godot این یعنی «انصراف/حذف بات» و فقط اگر لازم شد پیاده شود.
- حرکت نامعتبر: خطا گرفته و فقط لاگ می‌شود؛ وضعیت عوض نمی‌شود (`moves/in-game.ts`).

### ۳.۹ ناسازگاری‌های سورس با خودش (نه با قواعد بیرونی)

1. **Nope:** در دسته ۴ کارت، ولی ۵ تصویر و شمارش پیش‌بارگذاری ۵ است
   (`original-deck.ts` در برابر `public/assets/cards/nope/0..4.png` و `preloadImages.ts`).
   تصویر `nope/4.png` هرگز در بازی دیده نمی‌شود.
2. **Cat Card:** حلقهٔ ساخت دسته `i=0..3` و در هر دور ۵ کارت گونهٔ `i` اضافه می‌کند؛
   نتیجه ۴ گونه × ۵ نسخه به‌جای ۵ گونه × ۴ نسخه. تصویر گونهٔ پنجم (`cat_card/4.png`،
   Tacocat) وجود و پیش‌بارگذاری دارد ولی هرگز پخش نمی‌شود. جفت‌سازی همچنان کار می‌کند،
   اما توزیع گونه‌ها و شانس جفت با دستهٔ ۵گونه‌ای فرق دارد.
3. **Favor:** تصاویر `0` و `2` بایت‌به‌بایت یکسان‌اند و `1` و `3` هم یکسان؛ یعنی عملاً
   فقط ۲ تصویر یکتای Favor وجود دارد.
4. **`skip/3.png` در واقع JPEG است** (408×584) با پسوند .png؛ بقیهٔ کارت‌ها PNG حدود
   720×1000 هستند و پشت کارت JPEG ‏495×693 با EXIF است.
5. متن Rulebook داخل بازی «OFFICIAL RULES» عنوان دارد و نثرش متن رسمی‌طور است، اما
   پیاده‌سازی فقط کمبوی جفت گربه را دارد و دسته‌اش همان دو مورد بالا را کم دارد؛
   یعنی متن و پیاده‌سازی کاملاً بر هم منطبق نیستند.

تصمیم لازم پیش از مرحلهٔ موتور: دسته دقیقاً مثل سورس ساخته شود (با همین دو کمبود) یا
اصلاح شود (Nope ‏۵ تا، گربه ۵ گونه × ۴ نسخه)؟ پیشنهاد این گزارش: **اصلاح شود** و در
`rules-extract.json` هر دو حالت ثبت شده تا سازندهٔ موتور آگاهانه انتخاب کند؛
پیش‌فرض فایل JSON رفتار فعلی سورس است.

---

## ۴. موجودی گرافیک

جمع: **۴۳ فایل تصویری** (۴۲ کارت + favicon)، حدود ۲۹ مگابایت در `public/`.
هیچ تصویر دیگری (پس‌زمینه، آواتار، اسپرایت شیت) وجود ندارد؛ پس‌زمینه‌ها و افکت‌های UI
همه گرادیان CSS هستند. نگاشت تصویر: `/assets/cards/{name}/{index}.png`
(`src/client/entities/game-client.ts: getCardTexture`) و پیش‌بارگذاری همه در
`src/client/utils/preloadImages.ts`. کاربردها: دست بازیکن، دورریز، پیش‌نمایش کارت،
انیمیشن حرکت، اوورلی دیدن آینده و Defuse، و Rulebook (فقط گونهٔ 0 هر کارت).
پشت کارت برای دستهٔ کشیدن و کارت نامعلوم استفاده می‌شود (`DrawPile.tsx`، `game-client.ts`).

| مسیر | نوع واقعی | ابعاد | حجم | کاربرد / نکته |
|---|---|---|---:|---|
| `public/assets/cards/attack/0.png` | PNG | 720×1003 | 930,699 B | روی کارت «PARTY PACK» چاپ شده |
| `public/assets/cards/attack/1.png` | PNG | 720×998 | 933,162 B | گونهٔ Attack |
| `public/assets/cards/attack/2.png` | PNG | 720×1005 | 972,449 B | گونهٔ Attack |
| `public/assets/cards/attack/3.png` | PNG | 720×994 | 1,006,929 B | گونهٔ Attack |
| `public/assets/cards/back/0.jpg` | JPEG+EXIF | 495×693 | 86,833 B | پشت کارت / دستهٔ کشیدن |
| `public/assets/cards/cat_card/0.png` | PNG | 720×1005 | 732,710 B | گونهٔ گربه 0 |
| `public/assets/cards/cat_card/1.png` | PNG | 720×1016 | 580,327 B | گونهٔ گربه 1 |
| `public/assets/cards/cat_card/2.png` | PNG | 720×1003 | 477,316 B | گونهٔ گربه 2 |
| `public/assets/cards/cat_card/3.png` | PNG | 720×1007 | 599,679 B | گونهٔ گربه 3 |
| `public/assets/cards/cat_card/4.png` | PNG | 720×1012 | 532,042 B | Tacocat — «ORIGINAL EDITION»؛ هرگز پخش نمی‌شود ⚠️ |
| `public/assets/cards/defuse/0.png` | PNG | 720×1004 | 692,819 B | گونهٔ Defuse |
| `public/assets/cards/defuse/1.png` | PNG | 720×1011 | 666,458 B | گونهٔ Defuse |
| `public/assets/cards/defuse/2.png` | PNG | 720×999 | 803,138 B | گونهٔ Defuse |
| `public/assets/cards/defuse/3.png` | PNG | 720×1001 | 693,963 B | گونهٔ Defuse |
| `public/assets/cards/defuse/4.png` | PNG | 720×1011 | 672,360 B | گونهٔ Defuse |
| `public/assets/cards/defuse/5.png` | PNG | 720×1002 | 671,304 B | گونهٔ Defuse |
| `public/assets/cards/exploding_kitten/0.png` | PNG | 720×1005 | 810,584 B | گونهٔ گربهٔ انفجاری |
| `public/assets/cards/exploding_kitten/1.png` | PNG | 720×1003 | 744,081 B | گونهٔ گربهٔ انفجاری |
| `public/assets/cards/exploding_kitten/2.png` | PNG | 720×1001 | 940,941 B | گونهٔ گربهٔ انفجاری |
| `public/assets/cards/exploding_kitten/3.png` | PNG | 720×1011 | 856,765 B | گونهٔ گربهٔ انفجاری |
| `public/assets/cards/favor/0.png` | PNG | 720×1017 | 697,029 B | یکسان با `favor/2.png` |
| `public/assets/cards/favor/1.png` | PNG | 720×998 | 728,450 B | یکسان با `favor/3.png` |
| `public/assets/cards/favor/2.png` | PNG | 720×1017 | 697,029 B | تکراری |
| `public/assets/cards/favor/3.png` | PNG | 720×998 | 728,450 B | تکراری |
| `public/assets/cards/nope/0.png` | PNG | 720×1003 | 683,340 B | گونهٔ Nope |
| `public/assets/cards/nope/1.png` | PNG | 720×1003 | 746,565 B | گونهٔ Nope |
| `public/assets/cards/nope/2.png` | PNG | 720×1002 | 720,124 B | گونهٔ Nope |
| `public/assets/cards/nope/3.png` | PNG | 720×1003 | 745,117 B | گونهٔ Nope |
| `public/assets/cards/nope/4.png` | PNG | 720×1001 | 727,821 B | هرگز پخش نمی‌شود ⚠️ |
| `public/assets/cards/see_the_future/0.png` | PNG | 720×1016 | 761,335 B | گونهٔ See the Future |
| `public/assets/cards/see_the_future/1.png` | PNG | 720×1003 | 622,878 B | گونهٔ See the Future |
| `public/assets/cards/see_the_future/2.png` | PNG | 720×1005 | 663,575 B | گونهٔ See the Future |
| `public/assets/cards/see_the_future/3.png` | PNG | 720×1009 | 801,783 B | گونهٔ See the Future |
| `public/assets/cards/see_the_future/4.png` | PNG | 720×1019 | 672,697 B | گونهٔ See the Future |
| `public/assets/cards/shuffle/0.png` | PNG | 720×1000 | 681,246 B | گونهٔ Shuffle |
| `public/assets/cards/shuffle/1.png` | PNG | 720×999 | 819,329 B | گونهٔ Shuffle |
| `public/assets/cards/shuffle/2.png` | PNG | 720×1007 | 853,201 B | گونهٔ Shuffle |
| `public/assets/cards/shuffle/3.png` | PNG | 720×1010 | 841,101 B | گونهٔ Shuffle |
| `public/assets/cards/skip/0.png` | PNG | 720×1005 | 761,556 B | گونهٔ Skip |
| `public/assets/cards/skip/1.png` | PNG | 720×1002 | 741,231 B | گونهٔ Skip |
| `public/assets/cards/skip/2.png` | PNG | 720×999 | 767,426 B | گونهٔ Skip |
| `public/assets/cards/skip/3.png` | **JPEG** (پسوند .png) | 408×584 | 75,365 B | کیفیت/ابعاد متفاوت ⚠️ |
| `public/favicon.png` | PNG | 225×225 | 17,303 B | لوگوی گربهٔ گرادیانی روی قرمز؛ آیکن سایت |

مشاهدهٔ مستقیم دو نمونه (`attack/0.png` و `cat_card/4.png`) نشان می‌دهد تصاویر
**عکس/اسکن کارت فیزیکی رسمی** هستند: بافت کاغذ، چاپ «PARTY PACK» / «ORIGINAL EDITION»
در حاشیه، و متن و تصویر رسمی کارت. ابعاد ناهمگون (ارتفاع 994 تا 1019) هم با اسکن سازگار است.

## ۵. صدا و موسیقی

**هیچ فایل صوتی یا موسیقی در ریپو وجود ندارد** و هیچ کد پخش صدایی (Audio API و مانند آن)
هم در سورس نیست. برای Godot باید از صفر ساخته/تهیه شود (افکت کشیدن، بازی کارت، انفجار،
Defuse، Nope، برد/باخت و موسیقی پس‌زمینه) یا نسخهٔ اول بی‌صدا باشد.

## ۶. فونت، آیکن و سایر دارایی‌ها

- **فونت داخل ریپو نیست**؛ از npm می‌آید (`src/client/main.tsx`):
  `@fontsource/bebas-neue` (نمایشی/تیتر) و `@fontsource/barlow-semi-condensed`
  وزن‌های 400/600/700/800 (متن). هر دو خانواده از فونت‌های آزاد Google Fonts هستند
  (مجوز OFL) و از طریق Fontsource توزیع می‌شوند؛ برای Godot می‌توان فایل TTF همان‌ها را
  با نگه‌داشتن متن مجوز OFL آورد — ولی هیچ‌کدام فارسی ندارند، پس برای UI فارسی فونت
  فارسی جدا لازم است (مثلاً وزیرمتن).
- **آیکن فایلی وجود ندارد** (نه SVG جدا، نه آیکن‌پک). فقط چند SVG اینلاین در کد:
  آیکن اطلاعات Rulebook، آیکن ارسال چت، لوگوی GitHub در فوتر لابی؛ و ایموجی‌های
  💥 🃏 🎮 در متن‌های لابی/اوورلی مرگ. این‌ها دارایی قابل انتقال محسوب نمی‌شوند.
- سایر فایل‌ها: صفحات `imprint.html`/`privacy.html` + `legal.css` (حقوقی سایت، دور ریخته
  می‌شود)، `.env.example` (پیکربندی سرور)، workflowهای GitHub و Dockerfile (زیرساخت وب).

## ۷. وابستگی‌ها: دور ریختن یا نگه داشتن

از `package.json` (Node ≥ 24 الزامی):

| وابستگی | نقش در سورس | تصمیم برای Godot |
|---|---|---|
| `boardgame.io` ^0.50.2 | موتور نوبت/فاز/استیج، سوکت، لابی، random | **دور ریخته** — معادلش موتور GDScript خودمان است |
| `react`, `react-dom` ^19.3.1 | UI وب | **دور ریخته** — صحنه‌های Godot |
| `koa-static` ^5.0.0 | سرو استاتیک سمت سرور | **دور ریخته** |
| `@fontsource/bebas-neue`, `@fontsource/barlow-semi-condensed` | فونت UI | **قابل نگه‌داشتن به‌صورت فایل فونت** (OFL) + فونت فارسی جدا |
| dev: `vite`, `@vitejs/plugin-react`, `typescript`, `eslint` و پلاگین‌ها، `nodemon`, `@types/*` | بیلد/لینت/تایپ وب | **دور ریخته** |
| dev: `vitest` | تست منطق | دور ریخته؛ تست‌ها به تست GDScript (مثلاً GUT یا اسکریپت تست خودمان) بازنویسی می‌شوند |
| overrides: `socket.io`, `ws`, `qs`, `cookie`, `@koa/cors`, `nanoid` | پین‌های امنیتی زنجیرهٔ سرور | **دور ریخته** |

در Godot هیچ وابستگی خارجی لازم نیست؛ همه‌چیز با GDScript و گره‌های داخلی ساخته می‌شود.

## ۸. لایسنس و منشأ دارایی‌ها ⚠️

- `LICENSE`: **MIT، © 2025 Dominik** — برای «نرم‌افزار و فایل‌های مستندات همراهش».
  `package.json` فیلد `license` ندارد و `private: true` است.
- README صریح می‌گوید پروژه **fanmade** و «فقط برای اهداف آموزشی» است و اگر درخواست شود
  آفلاین می‌شود؛ فوتر لابی هم همین را می‌گوید. یعنی خود نویسنده هم ادعای حقی روی بازی
  اصلی ندارد.

ارزیابی هر دسته:

| دسته | پوشش MIT؟ | ارزیابی و توصیه |
|---|---|---|
| کد `src/` (منطق، UI، سرور) | بله، با نگه‌داشتن متن مجوز و کپی‌رایت | قابل استفاده/بازنویسی؛ در ریپوی Godot یک فایل NOTICE با اشاره به منشأ و MIT نگه داشته شود |
| تصاویر کارت‌ها (۴۲ فایل) | **نه به‌طور قابل اتکا** | اسکن کارت رسمی Exploding Kittens هستند (چاپ ORIGINAL EDITION/PARTY PACK روی خودشان). نویسندهٔ ریپو مالک این آثار نیست تا با MIT واگذارشان کند. **منتقل نشوند** مگر برای نمونهٔ خصوصی/آفلاین شخصی؛ برای هر انتشار (حتی رایگان/تلگرام/فروش) جایگزین اصلی/placeholder لازم است |
| favicon/لوگو | نامشخص | سیلوئت گربهٔ برند بازی به نظر می‌رسد؛ مثل کارت‌ها با آن رفتار شود |
| متن Rulebook داخل بازی | نامشخص | نثر رسمی‌طور با عنوان OFFICIAL RULES؛ عیناً کپی نشود، قوانین با متن خودمان (فارسی) بازنویسی شود |
| نام «Exploding Kittens» و نام کارت‌ها | علامت تجاری صاحب بازی | برای انتشار عمومی نام/برند عوض شود؛ نام‌های کارکردی کارت‌ها در کد داخلی مشکلی ندارد ولی روی محصول منتشرشده ریسک دارد |
| فونت‌های Bebas Neue و Barlow Semi Condensed | مجوز خودشان (OFL از Google Fonts/Fontsource) | قابل استفاده با نگه‌داشتن OFL؛ فونت فارسی هم با مجوز خودش |
| صدا | — | چیزی وجود ندارد که منتقل شود |

**توصیهٔ عملی:** موتور و قواعد را از روی سورس بازنویسی کنیم (MIT + ایدهٔ قواعد)،
اما از همان اول معماری تصویر کارت را طوری بچینیم که با یک پوشهٔ جایگزین عوض شود:
مرحلهٔ توسعه با placeholder/کارت‌های ترسیمی خودمان (نام + آیکن + رنگ هر نوع کارت،
۵ گونهٔ گربهٔ متمایز) و اگر بعداً مجوز/تصمیم انتشار روشن شد، فقط دارایی عوض شود.
استفاده از اسکن‌های رسمی فقط برای تست خصوصی روی دستگاه خود حسین قابل دفاع است،
نه برای بیلد منتشرشده یا فروش.

## ۹. نقشهٔ انتقال به Godot 4 (GDScript) و برآورد تلاش

ساختار پیشنهادی پروژهٔ Godot:

```text
godot/
├── project.godot
├── scenes/
│   ├── main.tscn            منوی اصلی / انتخاب تعداد بازیکن و بات
│   ├── table.tscn           میز: دسته‌ها، بازیکن‌ها دور میز، دست بازیکن
│   ├── card_view.tscn       نمایش یک کارت (رو/پشت، قابل کلیک/کشیدن)
│   └── overlays/            defuse.tscn, see_future.tscn, choose_player.tscn,
│                            give_card.tscn, nope_banner.tscn, winner.tscn, rules.tscn
├── scripts/
│   ├── core/                ★ موتور خالص، بدون وابستگی به صحنه (قابل تست)
│   │   ├── card_data.gd         نوع کارت، گونه، id (معادل ICard)
│   │   ├── deck_builder.gd      ساخت دستهٔ Original + تصمیم اصلاح Nope/گربه
│   │   ├── game_state.gd        حالت کامل + سریال‌سازی برای ذخیره/تست
│   │   ├── game_engine.gd       حرکت‌ها: play/draw/nope/favor/steal/defuse…
│   │   ├── turn_manager.gd      نوبت، turns_remaining، استیج تعاملی جاری
│   │   ├── pending_play.gd      پنجرهٔ Nope (تایمر ۳ ثانیه، قابل تنظیم/خاموش برای بات)
│   │   └── events.gd            سیگنال‌های رویداد برای انیمیشن/UI (معادل animation queue)
│   ├── ai/bot_player.gd         تصمیم‌گیری بات با همان API حرکت‌ها
│   ├── ui/                      کنترلر میز، دست، اوورلی‌ها، انیمیشن حرکت کارت
│   └── data/card_catalog.gd     کاتالوگ کارت‌ها از rules-extract.json
├── assets/cards/            placeholder/اصل خودمان: {name}/{index}.png + back
├── assets/fonts/            فونت فارسی + در صورت نیاز Bebas/Barlow با OFL
└── tests/                   تست موتور (پخش دست، Attack، Nope، Defuse، برد)
```

نگاشت مستقیم سورس ← Godot:

| سورس | Godot |
|---|---|
| `models/*.model.ts` | `core/card_data.gd` + `core/game_state.gd` (Dictionary/Resource) |
| `entities/card-types/*.ts` | جدول رفتار در `game_engine.gd` یا کلاس‌های کوچک هر کارت |
| `deck-types/original-deck.ts` + `setup/player-setup.ts` | `core/deck_builder.gd` |
| `entities/player.ts` / `players.ts` / `piles.ts` | متدهای `game_engine.gd` روی حالت |
| `moves/*.ts` | API عمومی موتور: `play_card()`, `draw_card()`, `play_nope()`, `request_card()`, `give_card()`, `steal_card()`, `defuse(insert_index)`, `close_future()` — با برگشت نتیجهٔ صریح |
| فاز/استیج boardgame.io | enum حالت در `turn_manager.gd` (بدون لابی) |
| `playerView`/فیلتر دید | تابع `view_for(player_id)` در موتور؛ UI فقط همان را رندر می‌کند، بات هم فقط همان را می‌بیند |
| `animation-queue.ts` | سیگنال رویداد با `visible_to`؛ UI انیمیشن ۵۰۰ms را پخش می‌کند |
| تایمر pending سمت کلاینت (`Board.tsx`) | `Timer` در موتور/UI؛ برای بازی تک‌نفره با بات می‌توان پنجره را کوتاه/حذف و Nope بات را فوری کرد (تصمیم طراحی) |
| اوورلی‌های React | صحنه‌های `overlays/` با همان جریان تعامل |
| تست‌های vitest | تست‌های GDScript معادل + سناریوهای Attack/Nope/Defuse |

برآورد تلاش هر مرحله (ساعت کاری متمرکز، تقریبی):

| مرحله | خروجی | برآورد |
|---|---|---:|
| ۱. همین گزارش + استخراج قواعد | REPORT_FA.md + rules-extract.json | انجام شد |
| ۲. موتور هستهٔ GDScript + تست | حالت، دسته، همهٔ حرکت‌ها، pending/Nope، برد/حذف؛ تست خودکار سناریوها | ۶–۱۰ ساعت |
| ۳. صحنهٔ میز و دست بازیکن | نمایش کارت‌ها (placeholder)، کشیدن/بازی، دورریز، نوبت، مرتب‌سازی دست | ۶–۱۰ ساعت |
| ۴. اوورلی‌های تعاملی | Defuse (اسلایدر عمق)، See Future، انتخاب هدف، دادن Favor، بنر Nope با تایمر، برنده | ۴–۷ ساعت |
| ۵. بات‌ها | بات سادهٔ قانون‌محور (بازی کارت مفید، Nope به‌موقع، Defuse) برای ۱ تا ۴ حریف | ۴–۸ ساعت |
| ۶. انیمیشن و پرداخت UX | حرکت کارت، صداهای ساخته‌شده/آزاد، فونت فارسی، قوانین فارسی داخل بازی | ۴–۸ ساعت |
| ۷. بیلد و تست روی دستگاه | خروجی اندروید/ویندوز، تست روی گوشی حسین، رفع باگ | ۳–۶ ساعت |

جمع تقریبی تا نسخهٔ قابل بازی تک‌نفره با بات: **۲۷ تا ۴۹ ساعت** کاری؛
بخش پرریسک نه موتور (قواعد روشن و کوچک‌اند) بلکه UX موبایل و تصمیم دارایی/لایسنس است.

## ۱۰. تصمیم‌های باز برای حسین

1. دسته مثل سورس بماند یا اصلاح شود؟ (پیشنهاد: Nope ‏۵ تا، گربه ۵ گونه × ۴ نسخه.)
2. تصویر کارت‌ها: placeholder/طراحی اصلی از اول، یا اسکن رسمی فقط برای نسخهٔ خصوصی؟
   (پیشنهاد گزارش: اصلی/placeholder؛ اسکن رسمی منتشر نشود.)
3. پنجرهٔ Nope در بازی با بات: تایمر ۳ ثانیه مثل سورس، کوتاه‌تر، یا Nope فوری بات؟
4. نام محصول نهایی اگر قرار به انتشار است (نام فعلی علامت تجاری صاحب بازی است).
