# Deskset — macOS Pencere Düzeni Yöneticisi

Pencere düzenlerinizi birden çok ekran ve macOS masaüstü (Space) genelinde
kaydedin, tek kısayolla geri getirin. macOS 13 ve sonrası için ücretsiz, açık
kaynaklı bir menü çubuğu uygulaması.

[macOS için indir](https://github.com/bilalucar/deskset/releases/latest) · [Kurulum](#kurulum) · [Kullanım](#kullanım) ·
[Kaynaktan derleme](#kaynaktan-derleme) · [Gizlilik (İngilizce)](../PRIVACY.md) ·
[MIT Lisansı](../LICENSE) · [English](../README.md)

![Deskset düzen yöneticisinde iki macOS masaüstüne yayılan örnek Kodlama düzeni](images/layout-manager.png)

## Özellikler

Uygulamalarınızı bir kez yerleştirin, düzen olarak kaydedin ve istediğiniz
zaman geri getirin.

- **Birden çok ekran ve masaüstü:** Her uygulama kendi ekranına ve masaüstüne
  (Space) döner. Eksik masaüstleri gerektiğinde oluşturulur.
- **Orantılı pencere boyutları:** Konumlar ekrana oranla saklanır, farklı
  çözünürlüklere uyum sağlar.
- **Her düzene bir kısayol:** Örneğin "Kodlama" için ⌃⌥⌘1, "Toplantı" için ⌃⌥⌘2.
- **Kapalı uygulamaları açar**, sonra yerleştirir. Bunu uygulama bazında
  kapatabilirsiniz.
- **Ekran eşleştirme:** Farklı sayıda ekran bağlıyken düzen uygulanmaz. "Bu
  Ekranlara Uyan Düzeni Uygula" uygun olanı seçer. İsterseniz monitör takıp
  çıkardığınızda bu işlem kendiliğinden yapılır.
- **Geri alma:** Düzen uygulandıktan sonra 30 dakika boyunca, aynı ekranlarda
  pencereleri eski yerlerine döndürür.
- **İçe/dışa aktarma:** Düzenleri `.deskset` dosyalarıyla Mac'ler arasında taşıyın.
- **Otomasyon:** Kestirmeler, Raycast, Alfred ya da bir betikten
  `deskset://apply?name=Kodlama`, `deskset://apply-matching` veya
  `deskset://undo` adresini açın.
- **Yerel veri:** Hesap ve analiz yok. Ayrıntılar için
  [Gizlilik](../PRIVACY.md) belgesine (İngilizce) bakın.
- Türkçe ve İngilizce arayüz.

## Kurulum

Evrensel DMG, Apple silicon ve Intel Mac'leri destekler. Yerel (ad hoc)
imzalıdır ve Apple noter onayı yoktur.

1. [Son sürümden](https://github.com/bilalucar/deskset/releases/latest)
   `Deskset-<sürüm>.dmg` dosyasını indirin.
2. DMG'yi açın, **Deskset**'i **Uygulamalar** klasörüne sürükleyin ve oradan açın.
   Sürükleme çalışmazsa Finder'da uygulamayı kopyalayıp bu klasöre yapıştırın.
3. Karşılama rehberini izleyerek **Erişilebilirlik** iznini verin.
4. **Sistem Ayarları → Masaüstü ve Dock → Mission Control** altında:
   - "Ekranların ayrı Space'leri olsun" **açık** olmalı (geçerli olması için
     oturumu kapatıp yeniden açın),
   - "Space'leri son kullanıma göre otomatik olarak yeniden düzenle" **kapalı**
     olmalı.

Gatekeeper ilk açılışı engellerse DMG'yi bu depodan indirdiğinizi doğrulayın.
macOS, **Sistem Ayarları → Gizlilik ve Güvenlik** bölümünde **Yine de Aç**
seçeneğini sunabilir. [Apple'ın ilk açılış rehberi](https://support.apple.com/en-us/102445)

İndirilen dosyayı doğrulamak için sürüm sayfasında SHA-256 dosyası var.
Deskset'i [kaynaktan da derleyebilirsiniz](#kaynaktan-derleme).

## Kullanım

1. Uygulamalarınızı istediğiniz gibi yerleştirin.
2. Menü çubuğu simgesi → **Mevcut Düzeni Kaydet…** ve bir ad verin.
3. **Düzenleri Yönet…** penceresinden düzene kısayol atayın.
4. İstediğiniz zaman kısayola basın ya da menüden düzeni seçin.

v1.0.0, algıladığı tüm uygulamaları düzene ekler. Yalnızca belirli uygulamaları
tutmak için kaydedilen düzende **Uygulamalar → ⋯ → Düzenden Çıkar** seçeneğini
kullanın. Ardından düzeni uygulayın.

Örnek: Editörü ana ekrana, tarayıcıyı ikinci ekrana yerleştirin, "Kodlama"
adıyla kaydedin ve ⌃⌥⌘1 kısayolunu atayın.

### Kestirmeler ile düzen uygulama

1. Deskset'te **Kodlama** adında bir düzen kaydedin.
2. **Kestirmeler** uygulamasını açın ve yeni bir kestirme oluşturun.
3. **URL'leri Aç** eylemini aratıp ekleyin.
4. URL alanına `deskset://apply?name=Kodlama` yazın.
5. Düzeni uygulamak için **Çalıştır**'a tıklayın. Dilerseniz kestirmeyi
   Kestirmeler'den menü çubuğuna, Dock'a ya da bir klavye kısayoluna ekleyin.

Adında boşluk olan bir düzen için boşlukları `%20` ile yazın. Örneğin
**Kodlama Modu** düzeni için:

```text
deskset://apply?name=Kodlama%20Modu
```

Ç, ş, ı gibi Türkçe harfler de kodlanır: **Derin Çalışma** düzeni
`deskset://apply?name=Derin%20%C3%87al%C4%B1%C5%9Fma` olur. Adresi elle
yazmak yerine düzeni **Düzenleri Yönet…** penceresinde seçin, ardından
Deskset ayarlarındaki **Otomasyon** bölümünden hazır adresi kopyalayın.

## İzinler ve sınırlamalar

- **Erişilebilirlik** izni, diğer uygulamaların pencerelerini taşıyıp
  boyutlandırmak ve Mission Control üzerinden masaüstü eklemek için gerekir.
- **Space desteği özel macOS API'lerini kullanır** (SkyLight), çünkü macOS'ta
  diğer uygulamaları masaüstleri arasında taşıyan herkese açık bir API yok. Bir
  macOS güncellemesi bu desteği bozabilir. Gerekli semboller yoksa Deskset
  pencereleri bulundukları masaüstünde düzenler.
- **Her uygulamanın tek penceresi** kaydedilir: en büyük penceresi.
- Bazı uygulamalar pencerelerinin taşınmasını veya boyutlandırılmasını sınırlar.
- Özel API kullandığı ve diğer uygulamaların pencerelerini denetlediği için
  Deskset Mac App Store'da yer almaz.

## Kaynaktan derleme

Derleme için desteklenen bir Mac'te tam Xcode 16.4 veya üzerini kullanın.
Deskset, macOS 13 ve sonrasını hedefler. İlk derleme Sparkle'ı indirir.

```sh
swift test                            # birim testleri
ARCHS=native ./scripts/build-app.sh   # bu Mac için dist/Deskset.app
./scripts/build-app.sh                # evrensel dist/Deskset.app
./scripts/make-dmg.sh                 # dist/Deskset-<sürüm>.dmg
```

Bu derlemeler ad hoc imzalıdır ve noter onaylı değildir. İmzalama ve noter
onayı için [Releasing](RELEASING.md), uygulamanın çalışma biçimi için
[Architecture](ARCHITECTURE.md) belgesine (İngilizce) bakın.

## Destek ve katkı

Sürümleri test ederek, belgeleri ve çevirileri iyileştirerek veya kod
göndererek katkıda bulunabilirsiniz. [Katkı rehberine](../CONTRIBUTING.md)
ve [yardım bekleyen işlere](https://github.com/bilalucar/deskset/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22)
göz atın. Projenin bakımı gönüllü olarak yapılır. Güvenlik açıklarını özel
olarak bildirmek için [Security](../SECURITY.md) belgesini okuyun.

[Derleme ve test sonuçlarını](https://github.com/bilalucar/deskset/actions) GitHub Actions’ta görebilirsiniz.

## Lisans

Deskset [MIT Lisansı](../LICENSE) ile sunulur. Sparkle ve bileşenleri kendi
lisanslarına tabidir. Derleme betiği lisans metinlerini uygulamanın
`Contents/Resources/Licenses` klasörüne kopyalar.
