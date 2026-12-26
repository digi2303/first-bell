# First Bell

[English](README.md)

Okuldan çok mail geliyor ve çoğu önemli değil. First Bell, önemli olanları bulan küçük bir Mac uygulaması: ödevler, teslim tarihleri ve gerçekten sana yazılmış mailler. Apple Mail’deki gelen kutunu okur ve menü çubuğunda kısa bir liste gösterir.

Ücretsizdir ve maillerin Mac’inden hiç çıkmaz.

**[Web sitesinden indir](https://digi2303.github.io/first-bell/tr/)**

<img src="site/images/popover-tr.png" width="380" alt="First Bell’de iki teslim tarihi ve iki önemli mail. Kişiler uydurmadır.">

## Neler yapar?

- Sabah, okul çıkışı ve akşam kısa bir özet hazırlar. Pazar günü haftanın özetini de verir.
- Türkçe ve İngilizce maillerdeki teslim tarihlerini bulur. İstersen bunları Anımsatıcılar’a veya Takvim’e ekler.
- Bitirdiğin mailleri ve teslim tarihlerini işaretlersin, liste kısa kalır.
- Öğretmenin yalnızca derste söylediği ödevler için kendi teslim tarihlerini eklemene izin verir.
- Bültenleri, reklamları ve “ödevin teslim edildi” maillerini atlar. Neyin neden atlandığını istediğin zaman görebilirsin.
- Eski özetlerinde arama yapar.
- Öğrenci Modu ve Öğretmen Modu vardır.
- Sıradaki teslim tarihini gösteren bir araç takımı vardır.

First Bell yalnızca okur. Mail gönderemez, taşıyamaz, silemez veya okundu olarak işaretleyemez.

## Neler gerekli?

- macOS 14 veya sonrası (Apple çipli veya Intel Mac)
- Apple Mail’e eklenmiş okul hesabın

Mac’inde Apple Intelligence varsa First Bell her mail için kısa bir cümle yazar. Yoksa mailin içinden işe yarar ilk cümleyi gösterir.

Şimdiye kadar yalnızca macOS 27 yüklü, Apple çipli bir Mac’te denedim. Eski sürümlerde ve Intel’de de çalışması gerekir ama bunu henüz kimse doğrulamadı. Denersen [nasıl gittiğini yaz](https://github.com/digi2303/first-bell/issues).

## Kurulum

1. İndirdiğin dosyayı aç ve First Bell’i Uygulamalar’ın üzerine sürükle.
2. First Bell’i aç. Mac’in, uygulamayı denetleyemediğini söyleyecek. O mesajı kapat.
3. Sistem Ayarları > Gizlilik ve Güvenlik’e gir, aşağı kaydır ve Yine de Aç’a tıkla. Bu düğme yalnızca bir saat kadar görünür.
4. Mac parolanı yaz. Bunu bir kez yapman yeterli.

macOS 14’te Control tuşunu basılı tutarak Uygulamalar’da First Bell’e tıklayabilir, Aç’ı seçip yeniden Aç’a tıklayabilirsin.

Uyarının nedeni şu: Apple yalnızca yıllık ücret ödeyen geliştiricilerin uygulamalarını denetliyor, ben bu ücreti ödemiyorum. Kodun tamamı burada, istersen kendin inceleyebilirsin.

## Bilmende fayda var

- Özetler yanlış olabilir. Önemli bir şeyse maili aç.
- First Bell özetleri ancak açıkken hazırlayabilir.
- Bazı okullar hesabını Apple Mail’de kullanmana izin vermez. First Bell bunu değiştiremez, okulunun bilgi işlem ekibine sorabilirsin.
- First Bell’in hiçbir okulla, Google’la veya Apple’la bağlantısı yoktur.

Neyi okuduğu ve kaydettiği [gizlilik sayfasında](PRIVACY.md#gizlilik) yazıyor. Uygulamayı kendin derlemek istersen adımlar [İngilizce sayfada](README.md#building-it-yourself).

## Lisans

[MIT](LICENSE). First Bell, [GRDB](https://github.com/groue/GRDB.swift) ve [Sparkle](https://sparkle-project.org) kullanır.
