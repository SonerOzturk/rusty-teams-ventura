# Rusty Teams for Intel macOS Ventura

This is an unofficial compatibility build of [Rusty Teams](https://github.com/danieldaeschle/rusty-teams), based on 0.9.0 (upstream commit `25e5d9f5a0a94a611f2700abd77c55b4d7dbe062`). It is not a Microsoft product. No login, authorization, or platform-security logic has been modified.

- Architecture: Intel `x86_64`. Target: macOS Ventura 13.7.8.
- Ventura uses the application's existing screen/window list instead of the Sonoma system picker.
- The build is ad-hoc signed, not notarized by Apple.
- Compilation and executable checks do not substitute for on-device testing. Login, camera, microphone, and sharing have not been verified on a Ventura Mac.

Download the Intel ZIP from the Ventura release. Unzip it, then move `Rusty Teams.app` to Applications. To try the interface without signing in:

```sh
open -n -a "/Applications/Rusty Teams.app" --args --demo
```

## Türkçe arayüz

Yeni paketi mevcut `Rusty Teams.app` kopyasının yerine koyun. Ayarlar
(**⌘+,**) → **Appearance and accessibility → Language → Türkçe**.
Mac’in dili Türkçeyse **Follow system** da Türkçeyi seçer.
Türkçe tarih ve sayı biçimleri için **Bölge → Türkiye** seçilebilir.
Paket aynı uygulama kimliğini kullanır; mevcut tarayıcı seçimini ve
oturum dosyalarını değiştiren bir kurulum adımı yoktur.

## Source changes

The Ventura path disables the macOS 14-only native picker in both the Rust and C++ layers, adds the Intel Mach-O target and adjusts GPUI's shader build to honor Cargo's target, not its host. To package using an appropriately recent macOS SDK and Xcode tools, the native entry point is:

```sh
MACOS_ARCH=x86_64 MACOSX_DEPLOYMENT_TARGET=13.0 scripts/build-macos.sh crates/app teams
```

The distributed candidate was prepared using a Linux cross-build with Rust 1.100.1, a macOS 13.3 SDK baseline, and newer C++ headers and weak ScreenCaptureKit linker definitions. It does not distribute any Apple SDK files.

## Intel macOS Monterey

Use the **Monterey** package, not the Ventura package. Its minimum OS is
macOS 12.3 (ScreenCaptureKit is present from 12.3). Both packages include the
Turkish language option and use the same app identifier.

For a native Intel build with an appropriate SDK:
```sh
MACOS_ARCH=x86_64 MACOSX_DEPLOYMENT_TARGET=12.3 scripts/build-macos.sh crates/app teams
```

The Monterey candidate must still be tried on a Monterey Mac. The current
Opera 142 Mac package declares macOS 13.0 as its minimum. A current, maintained
[Firefox release supporting Intel and Monterey](https://www.firefox.com/en-US/firefox/160.0.1/system-requirements/)
is an option for the sign-in browser; Rusty Teams login via Firefox on
Monterey has not been verified.

## Opera ile giriş

Kurulu Opera (standart `Opera.app`), Rusty Teams ayarlarında **Genel → Teams
oturum tarayıcısı** altında görünür. **Opera** seçildiğinde tercih saklanır ve
uygulama yeniden başlar; Terminal komutu gerekmez. İşletim sisteminin
varsayılan tarayıcısı değişmez. Otomatik seçim, desteklenen sistem
varsayılanını izler.

Güncel Opera sürümleri Monterey’i desteklemeyebilir. Monterey’de Opera
seçeneği için o makinede çalışan bir Opera kurulumu gerekir; güncel Firefox
Monterey’i destekleyen bir alternatiftir.

## Touch Bar kullanan Mac’lerde pencere kapanışı

Intel paketleri, GPUI’nin kullanmakta olduğu AccessKit macOS 0.26.3’e
[upstream gözlemci temizleme düzeltmesini](https://github.com/AccessKit/accesskit/pull/835)
uygular. VoiceOver veya sistemin Touch Bar ayarlarını kapatmak gerekmez.
Kapanış regresyon testi Intel macOS için derlendi; fiziksel Mac’te çalıştırılmadı.

Güncel Intel sürümü, Monterey 12.3 ve Ventura için **tek ZIP** olarak sunulur.
[Bu deponun Releases sayfasındaki](https://github.com/SonerOzturk/rusty-teams-ventura/releases)
`macOS-12.3-plus` paketini indirin. Eski sürümlerin ayrı ZIP’leri arşiv amaçlı durur.

## Microsoft Copilot’u kapatma

**Ayarlar → Genel → Sohbet asistanı → Microsoft Copilot** anahtarını kapatın.
Seçim bu uygulamada saklanır; Microsoft hesabınızı veya diğer Teams
istemcilerini değiştirmez. Microsoft’un sohbet asistanı ve yazım yardımı
kapanır; seçtiğiniz ayrı yerel yazım aracı varsa kullanılabilir.

## Dock simgesi ve pencere başlığı

**Ayarlar → Görünüm ve erişilebilirlik → Uygulama simgesi** bölümünden
uygulamada zaten bulunan **Microsoft Teams** simgesini seçebilirsiniz.
Uygulama açıkken Dock simgesi de değişir. Finder ve uygulama kapalıyken
görünen simge, imzalı uygulama paketinden gelir ve değiştirilmez.

Aynı sayfadaki **Pencere başlığında yalnızca Teams göster** seçeneği,
ana pencerenin başlığını değiştirir. Her iki tercih yerel olarak saklanır
ve birbirinden bağımsızdır. Uygulamanın adı, kimliği ve varsayılan
simgesi değişmez. Bu resmî Microsoft Teams uygulaması değildir.


## Teams toplantı bağlantılarını Rusty Teams'te açma (URL RC)

1. Yeni Intel aday paketindeki **Rusty Teams.app** dosyasını Uygulamalar'a taşıyın.
2. **Ayarlar → Genel → Varsayılan Teams uygulaması yap** seçeneğini kullanın.
3. Teams web sayfası masaüstü uygulamasını açmayı istediğinde Rusty Teams açılır.
   Toplantı önizlemesi gelir; katılmak için kullanıcı onayı gerekir.
4. Doğrudan HTTPS olayını test etmek için Terminal'de (sahte toplantı kodu):
   ```sh
   open -a "/Applications/Rusty Teams.app" "https://teams.microsoft.com/meet/123456789012?p=demo"
   ```
   msteams protokolünü test etmek için:
   ```sh
   open "msteams://teams.microsoft.com/meet/123456789012?p=demo"
   ```

Yalnız toplantı bağlantıları desteklenir; sohbet/kanal protokol bağlantıları
henüz yönlendirilmez. İlk giriş sırasında bağlantı bellekte bekletilir;
hesap değişimi/yeniden başlatma olursa tekrar tıklamak gerekir.

### İsteğe bağlı: Outlook HTTPS bağlantılarını otomatik yönlendirme

macOS uygulama bazında HTTPS alan adı atamaya izin vermez. Ayrı bir
**Rusty Teams Link Router** yardımcı uygulaması yalnızca sistemden gelen
Teams toplantı HTTPS bağlantılarını Rusty Teams'e iletir; diğer bağlantıları
seçtiğiniz tarayıcıya olduğu gibi verir.

- Actions aday derlemesindeki `Rusty-Teams-Link-Router-Intel` arşivini açın,
  yardımcı uygulamayı Uygulamalar'a taşıyın ve çalıştırın.
- Normal tarayıcınızı (örneğin Firefox) seçin.
- Ventura Sistem Ayarları → Masaüstü ve Dock → Varsayılan web tarayıcısı
  listesinde Rusty Teams Link Router'ı seçin. Listeye gelmiyorsa uygulamayı
  Finder'dan bir kez açın.
- Geri almak için aynı sistem ayarından önceki tarayıcıyı seçin.
- Tarayıcının kendi sekmesinde açılan bağlantılar varsayılan tarayıcı
  aracısına ulaşmayabilir; Teams sayfasındaki masaüstü uygulamasını aç
  seçeneği msteams protokolünü kullanır.

Router hiçbir URL'yi diske yazmaz ve ağ üzerinden göndermez. Normal tarayıcı
yolu yerelde saklanır. Router ve ana uygulama ad-hoc imzalanan adaylardır;
gerçek Ventura testi ayrıca yapılmalıdır.

### Aday paket CI

[Actions](https://github.com/SonerOzturk/rusty-teams-ventura/actions/workflows/ventura-intel.yml)
Intel runner'da macOS 13.0 hedefiyle derler, URL normalizasyon testlerini
çalıştırır, bundle protokolü ve mimarisini kontrol eder. Bu işlem bir
Ventura cihazında canlı görüşme testi yerine geçmez.
