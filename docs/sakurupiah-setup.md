# SakuRupiah setup untuk RanPOS (langganan paket)

Status jujur: integrasi ini belum live. Fungsi Edge Function
adalah stub yang mengembalikan 501 sampai owner memverifikasi
endpoint resmi SakuRupiah. Jangan klaim pembayaran langganan
berjalan sebelum langkah di bawah selesai dan diuji.

## Yang dibayar

- STARTER Rp49.000 per bulan.
- BUSINESS Rp199.000 per bulan.
- FREE Rp0, tanpa iklan, batas 50 produk dan 100 transaksi
  per bulan.

## Langkah owner

1. Buka dokumen resmi SakuRupiah. Catat:
   - Base URL API yang resmi.
   - Endpoint pembuatan invoice atau pembayaran.
   - Format request, header autentikasi, dan nama field.
   - Cara verifikasi callback atau webhook (HMAC atau signature).
2. Di Supabase Dashboard, Edge Functions, Secrets, set:
   - `SAKURUPIAH_API_ID`
   - `SAKURUPIAH_API_KEY`
   - `SAKURUPIAH_API_BASE`
   - `SAKURUPIAH_WEBHOOK_SECRET` (bila dipakai skema resmi)
3. Edit `supabase/functions/sakurupiah-create-subscription/index.ts`,
   ganti bagian TODO dengan panggilan resmi. Fungsi harus
   mengembalikan JSON `{ payment_url, reference, message }`.
4. Deploy:
   `supabase functions deploy sakurupiah-create-subscription`
   `supabase functions deploy sakurupiah-webhook`
5. Isi callback URL SakuRupiah dengan URL fungsi webhook,
   sesuai dokumen resmi.
6. Uji dari aplikasi: Paket dan Langganan, Upgrade ke STARTER,
   selesaikan pembayaran, periksa status langganan berubah
   setelah webhook terverifikasi.

## Aturan keamanan

- API ID dan API Key hanya hidup sebagai Edge Function Secrets.
- Jangan pernah menulis kunci ke kode Flutter, `.env` yang
  ikut build, screenshot, atau chat.
- Aplikasi Flutter hanya memanggil Edge Function dengan anon
  key, dan tidak pernah menerima kunci SakuRupiah.
- Sampai webhook terverifikasi, jangan menandai langganan
  sebagai lunas dari callback yang belum diperiksa.
