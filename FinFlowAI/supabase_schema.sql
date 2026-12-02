-- Esquema PostgreSQL completo e idempotente para FinFlow AI en Supabase (Individual + Empresa con Roles y RLS)
-- Ejecuta este script en el SQL Editor de tu proyecto Supabase.

create extension if not exists pgcrypto;

-- 1. Empresas
create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  invite_code text not null unique,
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

-- 2. Miembros y Roles de Empresa (Jefe / Subjefe / Trabajador)
create table if not exists public.company_members (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  email text not null,
  role text not null default 'Trabajador',
  status text not null default 'pending',
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(company_id, email)
);

-- 3. Perfiles de usuario
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  entity_type text not null default 'Persona Individual',
  individual_focus text not null default 'Freelancer / Proyectos',
  company_id uuid references public.companies(id) on delete set null,
  company_name text not null default '',
  company_role text not null default 'Jefe / Administrador',
  base_currency text not null default 'PEN',
  monthly_fixed_salary numeric not null default 0,
  salary_currency text not null default 'USD',
  salary_pay_day integer not null default 30,
  reserve_percent_target numeric not null default 20,
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists company_id uuid references public.companies(id) on delete set null;
alter table public.profiles add column if not exists company_name text not null default '';
alter table public.profiles add column if not exists company_role text not null default 'Jefe / Administrador';

-- 4. Transacciones (personales o compartidas por empresa)
create table if not exists public.transactions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  company_id uuid references public.companies(id) on delete cascade,
  created_by_email text not null default '',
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

alter table public.transactions add column if not exists company_id uuid references public.companies(id) on delete cascade;
alter table public.transactions add column if not exists created_by_email text not null default '';

-- 4B. Presupuestos Mensuales (personales o compartidos por empresa)
create table if not exists public.budgets (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  company_id uuid references public.companies(id) on delete cascade,
  category_name text not null,
  monthly_limit numeric not null,
  currency text not null default 'PEN',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 4C. Cuentas por Pagar / Cobrar (personales o compartidas por empresa)
create table if not exists public.pending_invoices (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  company_id uuid references public.companies(id) on delete cascade,
  title text not null,
  contact_name text not null default '',
  amount numeric not null,
  currency text not null default 'USD',
  type text not null,
  due_date timestamptz not null,
  is_paid boolean not null default false,
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 5. Funciones auxiliares SECURITY DEFINER (evitan recursión en RLS)
create or replace function public.is_company_member(p_company_id uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.company_members cm
    where cm.company_id = p_company_id
      and cm.status = 'active'
      and cm.user_id = auth.uid()
  ) or exists (
    select 1 from public.companies c
    where c.id = p_company_id and c.owner_id = auth.uid()
  );
$$;

create or replace function public.is_company_manager(p_company_id uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.companies c
    where c.id = p_company_id and c.owner_id = auth.uid()
  ) or exists (
    select 1 from public.company_members cm
    where cm.company_id = p_company_id
      and cm.status = 'active'
      and cm.user_id = auth.uid()
      and cm.role in ('Jefe / Administrador', 'Subjefe / Supervisor')
  );
$$;

-- RPC segura para unirse a una empresa por código de invitación (asignando el rol invitado o Trabajador)
create or replace function public.join_company_by_code(p_invite_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_company public.companies%rowtype;
  v_email text;
  v_role text;
begin
  if auth.uid() is null then
    raise exception 'No autenticado';
  end if;

  v_email := lower(coalesce(auth.jwt() ->> 'email', ''));

  select * into v_company
  from public.companies
  where upper(invite_code) = upper(trim(p_invite_code))
  limit 1;

  if not found then
    raise exception 'Código de empresa inválido';
  end if;

  select role into v_role
  from public.company_members
  where company_id = v_company.id
    and lower(email) = v_email
  limit 1;

  if v_role is null then
    v_role := 'Trabajador';
    insert into public.company_members (company_id, user_id, email, role, status, invited_by)
    values (v_company.id, auth.uid(), v_email, v_role, 'active', v_company.owner_id)
    on conflict (company_id, email)
    do update set user_id = auth.uid(), status = 'active';
  else
    update public.company_members
    set user_id = auth.uid(), status = 'active'
    where company_id = v_company.id and lower(email) = v_email;
  end if;

  return jsonb_build_object(
    'company_id', v_company.id,
    'company_name', v_company.name,
    'invite_code', v_company.invite_code,
    'role', v_role
  );
end;
$$;

-- RPC segura para invitar colaborador validando que el correo no tenga cuenta previa ni pertenezca a otra empresa
create or replace function public.invite_company_member(
  p_company_id uuid,
  p_email text,
  p_role text
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_email text;
begin
  if auth.uid() is null then
    raise exception 'No autenticado';
  end if;

  if not public.is_company_manager(p_company_id) then
    raise exception 'No tienes permisos para invitar colaboradores.';
  end if;

  v_email := lower(trim(coalesce(p_email, '')));
  if v_email = '' or position('@' in v_email) = 0 then
    raise exception 'Ingresa un correo electrónico válido.';
  end if;

  if exists (
    select 1 from auth.users u
    where lower(u.email) = v_email
  ) then
    raise exception 'Este correo ya tiene una cuenta registrada en FinFlow AI. El colaborador debe usar un correo nuevo.';
  end if;

  if exists (
    select 1 from public.company_members cm
    where lower(cm.email) = v_email
      and cm.company_id <> p_company_id
  ) then
    raise exception 'Este correo ya tiene una invitación pendiente en otra empresa.';
  end if;

  insert into public.company_members (company_id, email, role, status, invited_by)
  values (p_company_id, v_email, p_role, 'pending', auth.uid())
  on conflict (company_id, email)
  do update set role = excluded.role, status = 'pending', invited_by = auth.uid();
end;
$$;

-- RPC segura para activar invitaciones pendientes por correo al crear cuenta nueva
create or replace function public.claim_pending_company_invitations()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
  v_member record;
begin
  if auth.uid() is null then
    return null;
  end if;

  -- Nunca sobrescribir una cuenta que ya tiene perfil Individual o de otra Empresa
  if exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid()
  ) then
    return null;
  end if;

  v_email := lower(coalesce(auth.jwt() ->> 'email', ''));

  update public.company_members
  set user_id = auth.uid(), status = 'active'
  where lower(email) = v_email and status = 'pending';

  select cm.company_id, c.name as company_name, c.invite_code, cm.role
  into v_member
  from public.company_members cm
  join public.companies c on c.id = cm.company_id
  where cm.user_id = auth.uid() and cm.status = 'active'
  order by cm.created_at desc
  limit 1;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'company_id', v_member.company_id,
    'company_name', v_member.company_name,
    'invite_code', v_member.invite_code,
    'role', v_member.role
  );
end;
$$;

-- 6. Habilitar Row Level Security (RLS)
alter table public.companies enable row level security;
alter table public.company_members enable row level security;
alter table public.profiles enable row level security;
alter table public.transactions enable row level security;
alter table public.budgets enable row level security;
alter table public.pending_invoices enable row level security;

-- Políticas companies
drop policy if exists "Company members can view company" on public.companies;
create policy "Company members can view company"
  on public.companies for select
  using (public.is_company_member(id) or owner_id = auth.uid());

drop policy if exists "Authenticated user can create company" on public.companies;
create policy "Authenticated user can create company"
  on public.companies for insert
  with check (auth.uid() = owner_id);

drop policy if exists "Owner can update company" on public.companies;
create policy "Owner can update company"
  on public.companies for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

-- Políticas company_members
drop policy if exists "Members can view company members" on public.company_members;
create policy "Members can view company members"
  on public.company_members for select
  using (
    public.is_company_member(company_id)
    or user_id = auth.uid()
    or lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

drop policy if exists "Managers can invite company members" on public.company_members;
create policy "Managers can invite company members"
  on public.company_members for insert
  with check (
    public.is_company_manager(company_id)
    or (user_id = auth.uid() and exists (select 1 from public.companies c where c.id = company_id and c.owner_id = auth.uid()))
  );

drop policy if exists "Managers or self can update member" on public.company_members;
create policy "Managers or self can update member"
  on public.company_members for update
  using (
    public.is_company_manager(company_id)
    or lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

drop policy if exists "Managers can remove members" on public.company_members;
create policy "Managers can remove members"
  on public.company_members for delete
  using (public.is_company_manager(company_id) or user_id = auth.uid());

-- Políticas profiles
drop policy if exists "Users manage own profile" on public.profiles;
create policy "Users manage own profile"
  on public.profiles for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Políticas transactions (individual o empresa compartida por roles)
drop policy if exists "Users manage own transactions" on public.transactions;
drop policy if exists "Users or company members can read transactions" on public.transactions;
drop policy if exists "Users or company members can insert transactions" on public.transactions;
drop policy if exists "Users or managers can update transactions" on public.transactions;
drop policy if exists "Users or managers can delete transactions" on public.transactions;

create policy "Users or company members can read transactions"
  on public.transactions for select
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_member(company_id))
  );

create policy "Users or company members can insert transactions"
  on public.transactions for insert
  with check (
    auth.uid() = user_id
    and (company_id is null or public.is_company_member(company_id))
  );

create policy "Users or managers can update transactions"
  on public.transactions for update
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

create policy "Users or managers can delete transactions"
  on public.transactions for delete
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

-- Políticas budgets (individual o empresa compartida por roles)
drop policy if exists "Users or company members can read budgets" on public.budgets;
drop policy if exists "Users or managers can insert budgets" on public.budgets;
drop policy if exists "Users or managers can update budgets" on public.budgets;
drop policy if exists "Users or managers can delete budgets" on public.budgets;

create policy "Users or company members can read budgets"
  on public.budgets for select
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_member(company_id))
  );

create policy "Users or managers can insert budgets"
  on public.budgets for insert
  with check (
    auth.uid() = user_id
    and (company_id is null or public.is_company_manager(company_id))
  );

create policy "Users or managers can update budgets"
  on public.budgets for update
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

create policy "Users or managers can delete budgets"
  on public.budgets for delete
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

-- Políticas pending_invoices (individual o empresa compartida por roles)
drop policy if exists "Users or company members can read pending_invoices" on public.pending_invoices;
drop policy if exists "Users or managers can insert pending_invoices" on public.pending_invoices;
drop policy if exists "Users or managers can update pending_invoices" on public.pending_invoices;
drop policy if exists "Users or managers can delete pending_invoices" on public.pending_invoices;

create policy "Users or company members can read pending_invoices"
  on public.pending_invoices for select
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_member(company_id))
  );

create policy "Users or managers can insert pending_invoices"
  on public.pending_invoices for insert
  with check (
    auth.uid() = user_id
    and (company_id is null or public.is_company_manager(company_id))
  );

create policy "Users or managers can update pending_invoices"
  on public.pending_invoices for update
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

create policy "Users or managers can delete pending_invoices"
  on public.pending_invoices for delete
  using (
    (company_id is null and auth.uid() = user_id)
    or (company_id is not null and public.is_company_manager(company_id))
  );

-- 7. RPC segura para eliminación total de cuenta y datos (Apple Guideline 5.1.1(v))
create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_uid uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'No autenticado';
  end if;

  delete from public.transactions where user_id = v_uid;
  delete from public.budgets where user_id = v_uid;
  delete from public.pending_invoices where user_id = v_uid;
  delete from public.company_members where user_id = v_uid;
  delete from public.companies where owner_id = v_uid;
  delete from public.profiles where user_id = v_uid;
  delete from auth.users where id = v_uid;
end;
$$;
