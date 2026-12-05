-- RanPOS, pembayaran manual QRIS dan panel admin. Jalankan file
-- ini satu kali di SQL Editor setelah file Fase 1. Tabel
-- manual_payments menampung pengajuan paket yang dibayar manual
-- lewat kode QRIS milik usaha, beserta bukti bayar yang diunggah
-- ke bucket payment-proofs. Persetujuan dilakukan pemilik di panel
-- admin web, atau dengan PIN pemilik dari kartu tertunda di
-- aplikasi. Tidak ada payment gateway yang dipakai.
-- Satu akun pemilik per proyek, sama seperti skema Fase 1.

-- Pengajuan pembayaran manual. status: pending, approved,
-- rejected. reference sama dengan external_ref pada baris
-- subscriptions yang berstatus pending untuk pengajuan itu.
create table if not exists public.manual_payments (
  id text primary key,
  owner_id uuid not null default auth.uid(),
  plan text not null,
  status text not null default 'pending',
  amount_minor bigint not null default 0,
  expected_minor bigint not null default 0,
  proof_path text,
  reference text,
  submitted_by text,
  note text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_manual_payments_owner_created
  on public.manual_payments(owner_id, created_at desc);
create index if not exists idx_manual_payments_status
  on public.manual_payments(status);

alter table public.manual_payments enable row level security;
drop policy if exists owner_all on public.manual_payments;
create policy owner_all on public.manual_payments for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- Bucket privat untuk bukti bayar. Berkas disimpan di dalam folder
-- bernama id akun pemilik, misalnya <uid>/RANPOS-BUSINESS-....jpg.
insert into storage.buckets (id, name, public)
values ('payment-proofs', 'payment-proofs', false)
on conflict (id) do nothing;

drop policy if exists owner_read_proofs on storage.objects;
create policy owner_read_proofs on storage.objects for select
  to authenticated
  using (bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists owner_insert_proofs on storage.objects;
create policy owner_insert_proofs on storage.objects for insert
  to authenticated
  with check (bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists owner_update_proofs on storage.objects;
create policy owner_update_proofs on storage.objects for update
  to authenticated
  using (bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists owner_delete_proofs on storage.objects;
create policy owner_delete_proofs on storage.objects for delete
  to authenticated
  using (bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = auth.uid()::text);

comment on table public.manual_payments is 'Pengajuan paket berbayar manual lewat QRIS.';
