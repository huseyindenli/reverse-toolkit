/* examples/ornek.c - kullanim kilavuzunun C ornegi.
 *
 * Bu proje icin yazilmis kucuk sentetik kaynak.  Yalniz derlenir,
 * hic calistirilmaz.
 */

int en_buyuk(int a, int b)
{
    return a > b ? a : b;
}

int dizi_toplami(const int *dizi, int uzunluk)
{
    int toplam = 0;
    for (int i = 0; i < uzunluk; i++)
        toplam += dizi[i];
    return toplam;
}
