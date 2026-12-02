-- Roottoo People360: secure company approval and privileged role assignment
-- Apply AFTER 202612020001_people360_core.sql.

create or replace function public.approve_company_registration(p_company_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner_id uuid;
  v_status public.company_status;
begin
  if auth.uid() is null or not public.is_platform_admin() then
    raise exception 'Only a Roottoo Platform Admin can approve company registrations';
  end if;

  select status, created_by into v_status, v_owner_id
  from public.companies
  where id = p_company_id
  for update;

  if not found then raise exception 'Company registration not found'; end if;
  if v_status <> 'pending' then raise exception 'Only pending company registrations can be approved'; end if;

  update public.companies
    set status = 'approved', approved_by = auth.uid(), approved_at = now(), updated_at = now()
  where id = p_company_id;

  update public.company_memberships
    set role = 'owner', status = 'active'
  where company_id = p_company_id and user_id = v_owner_id;

  if not found then raise exception 'The registering user has no pending owner membership'; end if;

  insert into public.audit_logs(company_id, actor_user_id, action, entity_table, entity_id, metadata)
  values (p_company_id, auth.uid(), 'company_approved_owner_assigned', 'companies', p_company_id::text,
          jsonb_build_object('owner_user_id', v_owner_id));
end;
$$;

create or replace function public.assign_company_privileged_role(
  p_company_id uuid,
  p_target_user_id uuid,
  p_role public.member_role
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_role public.member_role;
  v_previous_role public.member_role;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_role not in ('owner'::public.member_role, 'hr_admin'::public.member_role) then
    raise exception 'This function only assigns Owner or HR Admin roles';
  end if;

  if not public.is_platform_admin() then
    select role into v_actor_role
    from public.company_memberships
    where company_id = p_company_id and user_id = auth.uid() and status = 'active';
    if v_actor_role is distinct from 'owner'::public.member_role then
      raise exception 'Only the company owner or Roottoo platform admin can assign owner or HR admin roles';
    end if;
  end if;

  if p_target_user_id = auth.uid() and not public.is_platform_admin() then
    raise exception 'A company owner cannot assign a privileged role to themselves';
  end if;

  select role into v_previous_role
  from public.company_memberships
  where company_id = p_company_id and user_id = p_target_user_id
  for update;
  if not found then raise exception 'The target user must first be added to this company'; end if;

  update public.company_memberships
    set role = p_role, status = 'active'
  where company_id = p_company_id and user_id = p_target_user_id;

  insert into public.audit_logs(company_id, actor_user_id, action, entity_table, entity_id, metadata)
  values (p_company_id, auth.uid(), 'privileged_role_assigned', 'company_memberships', p_target_user_id::text,
          jsonb_build_object('previous_role', v_previous_role, 'new_role', p_role));
end;
$$;

revoke all on function public.approve_company_registration(uuid) from public;
revoke all on function public.assign_company_privileged_role(uuid,uuid,public.member_role) from public;
grant execute on function public.approve_company_registration(uuid) to authenticated;
grant execute on function public.assign_company_privileged_role(uuid,uuid,public.member_role) to authenticated;

-- Platform Admin bootstrap (run once after creating the admin account in Supabase Auth):
-- insert into public.platform_admins(user_id)
-- select id from auth.users where lower(email) = lower('roottoo.innovation@gmail.com')
-- on conflict (user_id) do nothing;
