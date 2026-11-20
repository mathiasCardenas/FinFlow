-- Esquema PostgreSQL para FinFlow AI en Supabase (con Row Level Security)
-- Ejecuta este script en el SQL Editor de tu proyecto Supabase.

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  entity_type text not null default 'Persona Individual',
  individual_focus text not null default 'Freelancer / Proyectos',
  base_currency text not null default 'PEN',
  monthly_fixed_salary numeric not null default 0,
  salary_currency text not null default 'USD',
  salary_pay_day integer not null default 30,
  reserve_percent_target numeric not null default 20,
  updated_at timestamptz not null default now()
);

create table if not exists public.transactions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  type text not null,
  original_amount numeric not null,
  original_currency text not null,
  exchange_rate numeric not null,
  base_currency text not null,
  converted_amount numeric not null,
  date timestamptz not null,
  date_precision text not null default 'Fecha y hora exacta',
  category_name text not null,
  supplier_or_client text not null default '',
  operation_code text,
  receipt_fingerprint text,
  notes text not null default '',
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.transactions enable row level security;

create policy "Users manage own profile"
  on public.profiles for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users manage own transactions"
  on public.transactions for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
