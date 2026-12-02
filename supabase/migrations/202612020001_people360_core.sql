-- Roottoo People360: multi-tenant HRMS foundation
-- Apply in Supabase SQL Editor or with Supabase CLI migrations.
-- IMPORTANT: provision the first platform admin manually (see README).

create extension if not exists pgcrypto;

create type public.company_status as enum ('pending','approved','rejected','suspended');
create type public.member_role as enum ('owner','hr_admin','manager','employee','accounts');
create type public.member_status as enum ('pending','active','suspended');
create type public.subscription_status as enum ('pending','active','past_due','cancelled');
create type public.leave_status as enum ('pending','approved','rejected','cancelled');
create type public.payroll_status as enum ('draft','review','approved','paid');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.companies (
  id uuid primary key default gen_random_uuid(),
  legal_name text not null,
  display_name text not null,
  slug text not null unique,
  country_code char(2) not null default 'IN',
  currency_code char(3) not null default 'INR',
  timezone text not null default 'Asia/Kolkata',
  email text not null,
  phone text,
  website text,
  gstin text,
  address jsonb not null default '{}'::jsonb,
  status public.company_status not null default 'pending',
  created_by uuid not null references auth.users(id),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint companies_slug_format check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$')
);

create table public.company_branding (
  company_id uuid primary key references public.companies(id) on delete cascade,
  logo_path text,
  favicon_path text,
  primary_color text not null default '#1769B5',
  accent_color text not null default '#13A6A0',
  updated_at timestamptz not null default now()
);

create table public.company_memberships (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.member_role not null default 'employee',
  status public.member_status not null default 'pending',
  created_at timestamptz not null default now(),
  unique(company_id,user_id)
);

create table public.subscription_plans (
  id text primary key,
  name text not null,
  description text,
  monthly_price_paise bigint not null check (monthly_price_paise >= 0),
  annual_price_paise bigint not null check (annual_price_paise >= 0),
  employee_limit integer,
  features jsonb not null default '[]'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.company_subscriptions (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  plan_id text not null references public.subscription_plans(id),
  status public.subscription_status not null default 'pending',
  billing_cycle text not null default 'monthly' check (billing_cycle in ('monthly','annual')),
  starts_at timestamptz,
  ends_at timestamptz,
  provider text,
  provider_subscription_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index company_subscriptions_company_status_idx on public.company_subscriptions(company_id,status,ends_at desc);
create unique index one_active_subscription_per_company on public.company_subscriptions(company_id) where status='active';

create table public.departments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null,
  code text,
  created_at timestamptz not null default now(),
  unique(company_id,name), unique(company_id,code), unique(company_id,id)
);

create table public.designations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null,
  department_id uuid references public.departments(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(company_id,name), unique(company_id,id),
  foreign key(company_id,department_id) references public.departments(company_id,id)
);

create table public.employees (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  employee_code text not null,
  first_name text not null,
  last_name text,
  work_email text,
  personal_email text,
  phone text,
  date_of_birth date,
  date_of_joining date,
  employment_type text not null default 'full_time',
  employment_status text not null default 'active',
  department_id uuid references public.departments(id) on delete set null,
  designation_id uuid references public.designations(id) on delete set null,
  reporting_manager_id uuid references public.employees(id) on delete set null,
  work_location text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id,employee_code),
  unique(company_id,work_email),
  unique(company_id,id),
  foreign key(company_id,department_id) references public.departments(company_id,id),
  foreign key(company_id,designation_id) references public.designations(company_id,id),
  foreign key(company_id,reporting_manager_id) references public.employees(company_id,id)
);
create index employees_company_idx on public.employees(company_id);
create index employees_user_idx on public.employees(user_id);

create table public.attendance (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  employee_id uuid not null references public.employees(id) on delete cascade,
  work_date date not null,
  check_in timestamptz,
  check_out timestamptz,
  status text not null default 'present',
  source text not null default 'web',
  notes text,
  created_at timestamptz not null default now(),
  unique(employee_id,work_date),
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete cascade
);
create index attendance_company_date_idx on public.attendance(company_id,work_date desc);

create table public.leave_policies (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null,
  annual_quota numeric(6,2) not null default 0 check (annual_quota >= 0),
  paid boolean not null default true,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(company_id,name), unique(company_id,id)
);

create table public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  employee_id uuid not null references public.employees(id) on delete cascade,
  leave_policy_id uuid not null references public.leave_policies(id),
  start_date date not null,
  end_date date not null,
  days numeric(6,2) not null check (days > 0),
  reason text,
  status public.leave_status not null default 'pending',
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  check (end_date >= start_date),
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete cascade,
  foreign key(company_id,leave_policy_id) references public.leave_policies(company_id,id)
);
create index leave_requests_company_idx on public.leave_requests(company_id,status,start_date);

create table public.payroll_runs (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  period_start date not null,
  period_end date not null,
  status public.payroll_status not null default 'draft',
  currency_code char(3) not null default 'INR',
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  check (period_end >= period_start),
  unique(company_id,period_start,period_end), unique(company_id,id)
);

create table public.payroll_items (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  payroll_run_id uuid not null references public.payroll_runs(id) on delete cascade,
  employee_id uuid not null references public.employees(id) on delete cascade,
  basic_pay numeric(14,2) not null default 0,
  hra numeric(14,2) not null default 0,
  allowances numeric(14,2) not null default 0,
  bonus numeric(14,2) not null default 0,
  gross_pay numeric(14,2) not null default 0,
  pf_employee numeric(14,2) not null default 0,
  esi_employee numeric(14,2) not null default 0,
  professional_tax numeric(14,2) not null default 0,
  tds numeric(14,2) not null default 0,
  other_deductions numeric(14,2) not null default 0,
  net_pay numeric(14,2) not null default 0,
  payslip_path text,
  created_at timestamptz not null default now(),
  unique(payroll_run_id,employee_id),
  foreign key(company_id,payroll_run_id) references public.payroll_runs(company_id,id) on delete cascade,
  foreign key(company_id,employee_id) references public.employees(company_id,id) on delete cascade
);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  company_id uuid references public.companies(id) on delete set null,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity_table text not null,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- User profile is created automatically when Supabase Auth creates an account.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles(id,full_name,phone)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name',''), new.phone)
  on conflict (id) do nothing;
  return new;
end; $$;

drop trigger if exists on_auth_user_created_people360 on auth.users;
create trigger on_auth_user_created_people360 after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_platform_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.platform_admins where user_id = auth.uid()); $$;

create or replace function public.has_company_role(p_company_id uuid, p_roles public.member_role[] default null)
returns boolean language sql stable security definer set search_path = public
as $$
  select public.is_platform_admin() or exists (
    select 1 from public.company_memberships m
    join public.companies c on c.id=m.company_id
    join public.company_subscriptions s on s.company_id=c.id
    where m.company_id=p_company_id and m.user_id=auth.uid()
      and m.status='active' and c.status='approved'
      and s.status='active' and (s.starts_at is null or s.starts_at <= now()) and (s.ends_at is null or s.ends_at > now())
      and (p_roles is null or m.role = any(p_roles))
  );
$$;

-- Company registration is a controlled RPC: new company + owner membership are pending.
create or replace function public.register_company(
  p_legal_name text, p_display_name text, p_slug text, p_email text,
  p_phone text default null, p_website text default null, p_gstin text default null
) returns uuid language plpgsql security definer set search_path = public
as $$
declare v_company_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_legal_name,''))) < 2 or length(trim(coalesce(p_display_name,''))) < 2 then
    raise exception 'Company name is required';
  end if;
  if p_slug !~ '^[a-z0-9]+(?:-[a-z0-9]+)*$' then raise exception 'Use a lowercase URL slug'; end if;
  insert into public.companies(legal_name,display_name,slug,email,phone,website,gstin,created_by)
  values(trim(p_legal_name),trim(p_display_name),p_slug,lower(trim(p_email)),p_phone,p_website,p_gstin,auth.uid())
  returning id into v_company_id;
  insert into public.company_branding(company_id) values(v_company_id);
  insert into public.company_memberships(company_id,user_id,role,status)
  values(v_company_id,auth.uid(),'owner','pending');
  return v_company_id;
end; $$;
revoke all on function public.register_company(text,text,text,text,text,text,text) from public;
grant execute on function public.register_company(text,text,text,text,text,text,text) to authenticated;

-- Seed paid plans only. Prices are placeholders to be finalized before launch.
insert into public.subscription_plans(id,name,description,monthly_price_paise,annual_price_paise,employee_limit,features)
values
 ('starter','Starter','For small teams',99900,999000,25,'["Employee records","Attendance","Leave management","Basic reports"]'),
 ('growth','Growth','For growing businesses',249900,2499000,100,'["Starter features","Payroll workspace","Recruitment","Advanced reports"]'),
 ('business','Business','For established organizations',499900,4999000,500,'["Growth features","Multiple branches","Advanced roles","Priority support"]'),
 ('enterprise','Enterprise','For larger workforces',0,0,null,'["Business features","Custom limits","Dedicated onboarding","Custom integrations"]')
on conflict(id) do nothing;

-- Prevent HR admins from granting owner/platform-level tenant roles.
create or replace function public.guard_membership_role_changes()
returns trigger language plpgsql security definer set search_path = public
as $$
declare v_actor_role public.member_role;
begin
  if public.is_platform_admin() then return new; end if;
  select role into v_actor_role from public.company_memberships
    where company_id=new.company_id and user_id=auth.uid() and status='active';
  if v_actor_role is distinct from 'owner'::public.member_role then
    if new.role in ('owner','hr_admin') then
      raise exception 'Only the company owner or Roottoo platform admin can assign owner or HR admin roles';
    end if;
    if tg_op='UPDATE' and old.role in ('owner','hr_admin') and new.role <> old.role then
      raise exception 'Only the company owner or Roottoo platform admin can change owner or HR admin roles';
    end if;
  end if;
  return new;
end; $$;
create trigger guard_company_membership_role_changes
before insert or update on public.company_memberships
for each row execute function public.guard_membership_role_changes();

-- Enable RLS on every application table.
alter table public.profiles enable row level security;
alter table public.platform_admins enable row level security;
alter table public.companies enable row level security;
alter table public.company_branding enable row level security;
alter table public.company_memberships enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.company_subscriptions enable row level security;
alter table public.departments enable row level security;
alter table public.designations enable row level security;
alter table public.employees enable row level security;
alter table public.attendance enable row level security;
alter table public.leave_policies enable row level security;
alter table public.leave_requests enable row level security;
alter table public.payroll_runs enable row level security;
alter table public.payroll_items enable row level security;
alter table public.audit_logs enable row level security;

-- Profiles: users can view/update only their own basic profile; platform admin can view all.
create policy profiles_select_self_or_platform on public.profiles for select to authenticated
using (id=auth.uid() or public.is_platform_admin());
create policy profiles_update_self on public.profiles for update to authenticated
using (id=auth.uid()) with check (id=auth.uid());

create policy platform_admins_select_self on public.platform_admins for select to authenticated
using (user_id=auth.uid());

-- Company owners can see their own pending request; platform admins manage all companies.
create policy companies_select_member_or_admin on public.companies for select to authenticated
using (public.is_platform_admin() or exists(select 1 from public.company_memberships m where m.company_id=id and m.user_id=auth.uid()));
create policy companies_update_platform_only on public.companies for update to authenticated
using (public.is_platform_admin()) with check (public.is_platform_admin());

create policy branding_select_tenant on public.company_branding for select to authenticated
using (public.has_company_role(company_id));
create policy branding_write_hr on public.company_branding for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));

create policy memberships_select_self_or_hr on public.company_memberships for select to authenticated
using (user_id=auth.uid() or public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
create policy memberships_manage_hr on public.company_memberships for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));

create policy plans_read_authenticated on public.subscription_plans for select to authenticated using (active or public.is_platform_admin());
create policy plans_manage_platform on public.subscription_plans for all to authenticated
using (public.is_platform_admin()) with check (public.is_platform_admin());
create policy subscriptions_select_tenant_or_admin on public.company_subscriptions for select to authenticated
using (public.is_platform_admin() or exists(select 1 from public.company_memberships m join public.companies c on c.id=m.company_id where m.company_id=company_subscriptions.company_id and m.user_id=auth.uid() and m.status='active' and c.status='approved' and m.role in ('owner','accounts')));
create policy subscriptions_manage_platform on public.company_subscriptions for all to authenticated
using (public.is_platform_admin()) with check (public.is_platform_admin());

-- Tenant HR data: company_id is always checked against an active approved paid tenant membership.
create policy departments_tenant_all on public.departments for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
create policy designations_tenant_all on public.designations for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));

create policy employees_select_tenant_or_self on public.employees for select to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and user_id=auth.uid()));
create policy employees_insert_hr on public.employees for insert to authenticated
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
create policy employees_update_hr_only on public.employees for update to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
create policy employees_delete_hr on public.employees for delete to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));

create policy attendance_select_tenant_or_self on public.attendance for select to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager','accounts']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and exists(select 1 from public.employees e where e.id=employee_id and e.company_id=attendance.company_id and e.user_id=auth.uid())));
create policy attendance_insert_hr on public.attendance for insert to authenticated
with check (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]));
create policy attendance_update_hr on public.attendance for update to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]));

create policy leave_policies_read_tenant on public.leave_policies for select to authenticated
using (public.has_company_role(company_id));
create policy leave_policies_manage_hr on public.leave_policies for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
create policy leave_requests_select_tenant_or_self on public.leave_requests for select to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and exists(select 1 from public.employees e where e.id=employee_id and e.company_id=leave_requests.company_id and e.user_id=auth.uid())));
create policy leave_requests_insert_self_or_hr on public.leave_requests for insert to authenticated
with check (public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and status='pending' and reviewed_by is null and exists(select 1 from public.employees e where e.id=employee_id and e.company_id=leave_requests.company_id and e.user_id=auth.uid())));
create policy leave_requests_update_hr on public.leave_requests for update to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin','manager']::public.member_role[]));

create policy payroll_runs_select_accounts_hr on public.payroll_runs for select to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and exists(select 1 from public.payroll_items pi join public.employees e on e.id=pi.employee_id and e.company_id=pi.company_id where pi.payroll_run_id=payroll_runs.id and pi.company_id=payroll_runs.company_id and e.user_id=auth.uid())));
create policy payroll_runs_manage_accounts_hr on public.payroll_runs for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]));
create policy payroll_items_select_accounts_hr_or_self on public.payroll_items for select to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]) or (public.has_company_role(company_id,array['employee']::public.member_role[]) and exists(select 1 from public.employees e where e.id=employee_id and e.company_id=payroll_items.company_id and e.user_id=auth.uid())));
create policy payroll_items_manage_accounts_hr on public.payroll_items for all to authenticated
using (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]))
with check (public.has_company_role(company_id,array['owner','hr_admin','accounts']::public.member_role[]));

create policy audit_logs_select_hr on public.audit_logs for select to authenticated
using (public.is_platform_admin() or public.has_company_role(company_id,array['owner','hr_admin']::public.member_role[]));
-- Audit log writes are reserved for trusted database triggers/backend functions.

-- Private document bucket. Store objects as: <company_uuid>/<folder>/<filename>.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('people360-private','people360-private',false,10485760,array['image/png','image/jpeg','image/webp','application/pdf'])
on conflict(id) do nothing;
create policy people360_storage_read on storage.objects for select to authenticated
using (bucket_id='people360-private' and public.has_company_role(((storage.foldername(name))[1])::uuid));
create policy people360_storage_insert on storage.objects for insert to authenticated
with check (bucket_id='people360-private' and public.has_company_role(((storage.foldername(name))[1])::uuid,array['owner','hr_admin']::public.member_role[]));
create policy people360_storage_update on storage.objects for update to authenticated
using (bucket_id='people360-private' and public.has_company_role(((storage.foldername(name))[1])::uuid,array['owner','hr_admin']::public.member_role[]))
with check (bucket_id='people360-private' and public.has_company_role(((storage.foldername(name))[1])::uuid,array['owner','hr_admin']::public.member_role[]));
create policy people360_storage_delete on storage.objects for delete to authenticated
using (bucket_id='people360-private' and public.has_company_role(((storage.foldername(name))[1])::uuid,array['owner','hr_admin']::public.member_role[]));

-- Grants for Supabase API roles; RLS remains the enforcement layer.
grant usage on schema public to authenticated;
grant execute on function public.is_platform_admin() to authenticated;
grant execute on function public.has_company_role(uuid,public.member_role[]) to authenticated;
grant select,update on public.profiles to authenticated;
grant select on public.platform_admins to authenticated;
grant select,update on public.companies to authenticated;
grant select,insert,update,delete on public.company_branding, public.company_memberships,
 public.departments,public.designations,public.employees,public.attendance,
 public.leave_policies,public.leave_requests,public.payroll_runs,public.payroll_items to authenticated;
grant select on public.audit_logs to authenticated;
grant select on public.subscription_plans to authenticated;
grant select,insert,update,delete on public.company_subscriptions to authenticated;
grant usage,select on sequence public.audit_logs_id_seq to authenticated;

-- Bootstrap the first platform administrator manually after creating the admin Auth user:
-- insert into public.platform_admins(user_id) values ('<AUTH_USER_UUID>');
