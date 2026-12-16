# Publishing `jet_core` and `jet_charts_core`

The release checklist of the two packages that go to pub.dev (decision
[0031](decisions/0031-publish-jet-core-and-jet-charts-core.md)). `jet_charts_flutter` and
`jet_office` are not published: an app takes them by git at the commit of a
release ([`migrating.md`](../packages/jet_charts_flutter/docs/migrating.md),
"Depending on it").

**Only the owner publishes** (point 9). An upload cannot be undone, so nobody
else runs `dart pub publish` without `--dry-run`, logs in to pub.dev or asks
for a password or a token. The owner's steps are in Turkish; the rest is for
whoever prepares the release.

## Releases

`tool/release_compare.sh` takes the commit of the last release from this table,
one per package.

| Package | Version | Commit | Tag | Date |
|---|---|---|---|---|
| `jet_core` | 0.1.0 | `220f65790cf78421c2975107179a9641fc9421ac` | `jet-2026-12-16` | 2026-12-16 |
| `jet_charts_core` | 0.1.0 | `220f65790cf78421c2975107179a9641fc9421ac` | `jet-2026-12-16` | 2026-12-16 |

## 1. Choose the versions

For each core whose `lib/` changed since its release:

- Compare with the last release, on a committed tree:
  `tool/release_compare.sh <commit of the last release>`. When the two cores
  were last released from two commits, run it for each and read that core's
  verdict. It must exit 0.
- **Read the note it prints about tests that import `src/`.** Such a test may
  break with a refactor, so its errors change no verdict, and most members of
  the public classes are used by such tests only. A renamed or removed public
  field can therefore end in exit 0. For every name in the note, look whether
  it is public; if it is, the minor goes up.
- Look by eye for what it cannot see (its header has the list), in
  `git diff <commit of the last release> -- packages/jet_core/lib packages/jet_charts_core/lib`
  and the pubspecs:
  - a new enum member or a new subtype of a sealed class;
  - a new member of an interface others implement, such as `TextMeasurer`;
  - a changed public member or parameter that no test uses;
  - other words in a tooltip or a summary;
  - another value of a theme or another default;
  - a raised lower SDK bound;
  - an output that changed for a case outside the script's corpus.

  Each of them raises the minor, unless it breaks no user's code and moves no
  output.
- **A minor of `jet_core` never goes up alone.** The `jet_charts_core` on
  pub.dev needs the old minor, so no app could take both. Release a new
  `jet_charts_core` with it, even when nothing else in it changed: a new minor
  when `jet_core`'s formatted text changed, as its labels are that text, or
  when its own lowest Dart SDK goes up, else a patch. `published_packages_test.dart`
  fails without one.

Then, in one commit: the core's `version:` without `-dev`, the constraint
`^<version>` in every pubspec that names it, the changelog's first heading, the
line in `tool/released_packages.txt`
(`test/architecture/published_packages_test.dart` prints the digest;
`jet_charts_core`'s line ends in its `jet_core` constraint) and, for a new minor
of `jet_charts_core`, `packages/jet_charts_core/test/goldens_release.txt`
(`release_pin_test.dart` prints its line). As long as a
version is not on pub.dev, a change to `lib/` rewrites that digest and leaves
the version alone.

## 2. Check the release commit

On the commit of `main` that will be released, pushed, with a clean tree:

1. Nothing the release waits for is open. For `0.1.0`: the Excel check E4 is
   recorded (`packages/jet_charts_core/docs/excel-checks.md`, "J5 values") and
   its values are followed, and 0031 is Accepted.
2. `bash tool/gate.sh` exits 0.
3. The validation chain of [`AGENTS.md`](../AGENTS.md), "Validation", passes.
4. `tool/consume_check.sh <sha>` exits 0.
5. The CI job `sdk-floor`, or the same commands by hand in a scratch clone,
   passes on the lowest Flutter version the cores promise.
6. Both dry runs exit 0 with "Package has 0 warnings." and list only
   `CHANGELOG.md`, `LICENSE`, `README.md`, `analysis_options.yaml`, `example`,
   `lib` and `pubspec.yaml`:

```bash
(cd packages/jet_core && dart pub publish --dry-run)
```

```bash
(cd packages/jet_charts_core && dart pub publish --dry-run)
```

Then tag the commit `jet-YYYY-MM-DD`, with the versions of all four packages in
the tag's message, and push the tag (decision
[0029](decisions/0029-j5-jet-side.md), point 8). A pushed tag is never moved: a
second one of the same day ends in `-2`.

## 3. Sahibin adımları: yükleme

Bu bölümü yalnızca sen yaparsın. **Yükleme geri alınamaz**: yüklenen bir sürüm
silinemez ve aynı numarayla yeniden yüklenemez. Aşağıda `jet-YYYY-MM-DD` yerine
sana verilen etiketi yaz. Bu sürümde yalnızca bir paket yükleniyorsa ötekinin
adımını atla.

### Hazırlık

1. Depoyu etiketten, yeni bir klasöre al. Böylece bilgisayarındaki yerel bir
   dosya pakete karışamaz. Klasörde eskiden kalma bir `jet-release` varsa önce
   onu başka bir yere taşı.

   ```bash
   git clone --branch jet-YYYY-MM-DD https://github.com/a-urel/jet-office.git jet-release
   ```

   ```bash
   cd jet-release && flutter pub get
   ```

   Aşağıdaki `dart pub publish` komutlarının önünde `flutter --version` var;
   onu silme. Flutter,
   sürüm dosyasını bazen siler ve `dart` o zaman "Because jet_charts_gallery
   requires the Flutter SDK, version solving failed." deyip durur.
   `flutter --version` dosyayı geri yazar. Bu iletiyi yine de görürsen hiçbir
   şey yüklenmemiştir; aynı komutu yeniden çalıştır.

2. pub.dev'e giriş yap. Tarayıcı açılır; `jet_print` paketini yayımlayan
   hesapla giriş yap. Parolanı veya anahtarını kimseye verme, kimse senden
   istemez.

   ```bash
   dart pub login
   ```

### `jet_core`

3. Önce deneme. Bu komut hiçbir şey yüklemez.

   ```bash
   (cd packages/jet_core && flutter --version && dart pub publish --dry-run)
   ```

   Şunlara bak:
   - Son satırlarda `Package has 0 warnings.` yazmalı.
   - Sürüm, sana söylenen sürüm olmalı (ilk yayında `0.1.0`).
   - Dosya listesinde `test`, `docs`, `tool`, `benchmark` veya `AGENTS.md`
     olmamalı.

   Biri tutmuyorsa dur ve yükleme.

4. Yükle. Komut dosya listesini yeniden gösterir ve onay ister; `y` yaz.
   **Bundan sonra geri dönüş yok.**

   ```bash
   (cd packages/jet_core && flutter --version && dart pub publish)
   ```

5. Kontrol et: <https://pub.dev/packages/jet_core> sayfasında yeni sürüm,
   README ve örnek görünmeli. API sayfaları ve puan birkaç dakika sonra gelir,
   onları bekleme. Ardından 4. bölümdeki deneme yapılır (istersen sen, istersen
   yayını hazırlayan). **Bu deneme geçmeden 6. adıma geçme.**

### `jet_charts_core`

6. Aynı iki komut, aynı bakışla:

   ```bash
   (cd packages/jet_charts_core && flutter --version && dart pub publish --dry-run)
   ```

   ```bash
   (cd packages/jet_charts_core && flutter --version && dart pub publish)
   ```

7. <https://pub.dev/packages/jet_charts_core> sayfasına aynı şekilde bak ve
   yayını hazırlayana bitti de.

Bir yükleme reddedilirse hata iletisini olduğu gibi ilet ve başka bir şey
deneme. Reddedilen bir yükleme pub.dev'de iz bırakmaz.

## 4. Check each package on pub.dev

In an empty folder outside the repository, after the upload of `jet_core`
(the version is the one just uploaded):

```bash
dart create -t console jet_try
```

```bash
cd jet_try && dart pub add jet_core:^0.1.0
```

Put the first six lines of the code in its README into `main` of
`bin/jet_try.dart`, with
`import 'package:jet_core/jet_core.dart';`, and run `dart run`. It prints
`(1,234.50)`. Only then is `jet_charts_core` uploaded.

After that, `dart pub add jet_charts_core:^0.1.0` in the same folder. The
`pubspec.lock` names both packages with `source: hosted` at the new versions.

## 5. After the upload

1. `tool/consume_check.sh --published <sha>` exits 0.
2. Write the commit, the tag and the date into the table above, for each
   package that was uploaded.
3. Tell the packages that wait for it. For `0.1.0` that is `jet_print`, which
   replaces its two git entries by `^0.1.0`.
4. The next change to a core's `lib/` gives it its next `-dev.1` version, its
   changelog a first heading `## <that version>` and every pubspec that names it
   the constraint `^<that version>`, in the same commit (point 6);
   `published_packages_test.dart` and the core's `published_files_test.dart`
   fail until it does. From
   then until the next release an app needs the overrides of
   [`migrating.md`](../packages/jet_charts_flutter/docs/migrating.md), "Between
   two releases".

## If something fails

- **`jet_core` is refused** (its name is too like another one, or a check of
  the server fails). Nothing is up. Fix it and start again at part 2, with a new
  tag.
- **`jet_charts_core` is refused.** The new `jet_core` stays up and does no
  harm. Fix `jet_charts_core` in a new commit, do part 2 for it, and go on from
  the new tag. The table then has two commits. If the fix touches `jet_core`'s
  `lib/`, that package gets a new version too.
- **A defect is found after the upload.** Release a new version: a patch when no
  output and no public name changes, else the next minor.
- **A version nobody should install** can be retracted by the owner, on the
  package's admin page on pub.dev, within seven days of its upload. It stays
  there for those whose lock file names it, so a new version is the first
  choice.
