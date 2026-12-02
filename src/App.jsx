import React, { useEffect, useMemo, useState } from 'react';
import { supabase, isSupabaseConfigured } from './lib/supabase';
import { Activity, Building2, CalendarDays, CheckCircle2, CircleDollarSign, Clock3, FileText, LayoutDashboard, LogOut, Plus, ShieldCheck, Users, Wallet } from 'lucide-react';

const plans = [
  { id: 'starter', name: 'Starter', price: '₹999 / month', limit: 'Up to 25 employees' },
  { id: 'growth', name: 'Growth', price: '₹2,499 / month', limit: 'Up to 100 employees' },
  { id: 'business', name: 'Business', price: '₹4,999 / month', limit: 'Up to 500 employees' },
  { id: 'enterprise', name: 'Enterprise', price: 'Custom pricing', limit: 'Custom employee limit' }
];
const money = value => new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 0 }).format(Number(value || 0));

function Brand({ light = false }) {
  return <div className={`brand ${light ? 'brand-light' : ''}`}><div className="brand-mark">P<span>360</span></div><div><strong>Roottoo <em>People360</em></strong><small>HRMS PLATFORM</small></div></div>;
}
function Notice({ children, type = 'info' }) { return <div className={`notice ${type}`}>{children}</div>; }
function Field({ label, ...props }) { return <label className="field"><span>{label}</span><input {...props} /></label>; }

export default function App() {
  const [session, setSession] = useState(null);
  const [loading, setLoading] = useState(true);
  const [page, setPage] = useState('home');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const [isAdmin, setIsAdmin] = useState(false);
  const [memberships, setMemberships] = useState([]);
  const [companies, setCompanies] = useState([]);
  const [selectedCompany, setSelectedCompany] = useState(null);
  const [employees, setEmployees] = useState([]);
  const [attendance, setAttendance] = useState([]);
  const [leaveRequests, setLeaveRequests] = useState([]);
  const [plansList, setPlansList] = useState(plans);

  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    supabase.auth.getSession().then(({ data }) => { setSession(data.session); setLoading(false); });
    const { data: listener } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => listener.subscription.unsubscribe();
  }, []);

  useEffect(() => { if (session?.user) loadWorkspace(); else { setIsAdmin(false); setMemberships([]); setCompanies([]); setSelectedCompany(null); } }, [session?.user?.id]);

  async function loadWorkspace() {
    setBusy(true); setError('');
    try {
      const { data: admin, error: adminErr } = await supabase.rpc('is_platform_admin');
      if (adminErr) throw adminErr;
      setIsAdmin(Boolean(admin));
      const { data: memberRows, error: memberErr } = await supabase.from('company_memberships').select('id,company_id,role,status,companies(id,legal_name,display_name,slug,status,country_code,currency_code)');
      if (memberErr) throw memberErr;
      setMemberships(memberRows || []);
      if (admin) {
        const { data, error: cErr } = await supabase.from('companies').select('*').order('created_at', { ascending: false });
        if (cErr) throw cErr;
        setCompanies(data || []);
      }
      const active = (memberRows || []).find(m => m.status === 'active' && m.companies?.status === 'approved');
      if (active) setSelectedCompany(active.companies);
      const { data: planData } = await supabase.from('subscription_plans').select('id,name,monthly_price_paise,employee_limit,active').eq('active', true);
      if (planData?.length) setPlansList(planData.map(p => ({ ...p, price: p.monthly_price_paise ? money(p.monthly_price_paise / 100) + ' / month' : 'Custom pricing', limit: p.employee_limit ? `Up to ${p.employee_limit} employees` : 'Custom employee limit' })));
    } catch (e) { setError(e.message || 'Unable to load workspace.'); }
    finally { setBusy(false); }
  }

  useEffect(() => { if (selectedCompany?.id) loadCompanyData(selectedCompany.id); }, [selectedCompany?.id]);
  async function loadCompanyData(companyId) {
    const [e, a, l] = await Promise.all([
      supabase.from('employees').select('id,employee_code,first_name,last_name,work_email,employment_status,department_id').eq('company_id', companyId).order('created_at', { ascending: false }).limit(100),
      supabase.from('attendance').select('id,employee_id,work_date,status,check_in,check_out').eq('company_id', companyId).order('work_date', { ascending: false }).limit(100),
      supabase.from('leave_requests').select('id,employee_id,start_date,end_date,days,status,reason').eq('company_id', companyId).order('created_at', { ascending: false }).limit(50)
    ]);
    if (!e.error) setEmployees(e.data || []); if (!a.error) setAttendance(a.data || []); if (!l.error) setLeaveRequests(l.data || []);
  }

  async function signIn(email, password) {
    setBusy(true); setError(''); setMessage('');
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) setError(error.message); else setPage('workspace');
    setBusy(false);
  }
  async function signUp(fullName, email, password) {
    setBusy(true); setError(''); setMessage('');
    const { data, error } = await supabase.auth.signUp({ email, password, options: { data: { full_name: fullName } } });
    if (error) setError(error.message);
    else if (data.session) { setMessage('Account created. You can now submit your company registration for Roottoo approval.'); setPage('register-company'); }
    else { setMessage('Account created. Verify your email, sign in, then submit your company registration.'); setPage('login'); }
    setBusy(false);
  }
  async function registerCompany(form) {
    setBusy(true); setError(''); setMessage('');
    const { data, error } = await supabase.rpc('register_company', {
      p_legal_name: form.legalName, p_display_name: form.displayName, p_slug: form.slug,
      p_email: form.email, p_phone: form.phone || null, p_website: form.website || null, p_gstin: form.gstin || null
    });
    if (error) setError(error.message);
    else { setMessage(`Company registration submitted (reference: ${data}). Roottoo approval and paid subscription activation are required before workspace access.`); await loadWorkspace(); setPage('workspace'); }
    setBusy(false);
  }
  async function signOut() { await supabase.auth.signOut(); setPage('home'); }
  async function adminApprove(companyId) {
    setBusy(true); setError(''); setMessage('');
    const { error } = await supabase.rpc('approve_company_registration', { p_company_id: companyId });
    if (error) setError(error.message);
    else { setMessage('Company approved and its first Company Owner activated. Verify payment separately before activating a paid plan.'); await loadWorkspace(); }
    setBusy(false);
  }
  async function adminActivateSubscription(companyId, planId) {
    setBusy(true); setError('');
    const { error: oldErr } = await supabase.from('company_subscriptions').update({ status: 'cancelled', ends_at: new Date().toISOString() }).eq('company_id', companyId).eq('status', 'active');
    if (oldErr) { setError(oldErr.message); setBusy(false); return; }
    const { error } = await supabase.from('company_subscriptions').insert({ company_id: companyId, plan_id: planId, status: 'active', billing_cycle: 'monthly', starts_at: new Date().toISOString(), ends_at: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString() });
    if (error) setError(error.message); else { setMessage('Paid subscription marked active. Use this action only after payment has been verified.'); await loadWorkspace(); }
    setBusy(false);
  }
  async function addEmployee(form) {
    if (!selectedCompany) return;
    setBusy(true); setError('');
    const { error } = await supabase.from('employees').insert({ company_id: selectedCompany.id, employee_code: form.code, first_name: form.firstName, last_name: form.lastName || null, work_email: form.email || null, date_of_joining: form.joining || null, employment_type: form.type });
    if (error) setError(error.message); else { setMessage('Employee added.'); await loadCompanyData(selectedCompany.id); }
    setBusy(false);
  }

  if (!isSupabaseConfigured) return <SetupScreen />;
  if (loading) return <div className="loading">Loading Roottoo People360…</div>;
  if (!session) return <><Header onLogin={() => setPage('login')} onRegister={() => setPage('signup')} /><main>{page === 'login' ? <AuthCard mode="login" busy={busy} error={error} message={message} onSubmit={signIn} onSwitch={() => setPage('signup')} /> : page === 'signup' ? <AuthCard mode="signup" busy={busy} error={error} message={message} onSubmit={signUp} onSwitch={() => setPage('login')} /> : <Landing onLogin={() => setPage('login')} onRegister={() => setPage('signup')} />}</main><Footer /></>;

  return <><Header user={session.user} onLogout={signOut} onRegisterCompany={() => setPage('register-company')} onWorkspace={() => setPage('workspace')} />
    {error && <div className="global-alert error">{error}</div>}{message && <div className="global-alert success">{message}</div>}
    {page === 'register-company' ? <CompanyRegistration busy={busy} error={error} onSubmit={registerCompany} /> :
      <div className="app-shell"><aside className="sidebar"><Brand light /><div className="side-label">WORKSPACE</div><button className="side-link active"><LayoutDashboard size={17}/> Overview</button>{isAdmin && <button className="side-link" onClick={() => setPage('admin')}><ShieldCheck size={17}/> Platform admin</button>}<button className="side-link" onClick={() => setPage('register-company')}><Building2 size={17}/> Register company</button><div className="side-bottom">Powered by Roottoo Innovation</div></aside>
        <section className="content">{page === 'admin' && isAdmin ? <AdminPanel companies={companies} plans={plansList} busy={busy} onApprove={adminApprove} onActivateSubscription={adminActivateSubscription} /> : <Workspace memberships={memberships} selectedCompany={selectedCompany} setSelectedCompany={setSelectedCompany} employees={employees} attendance={attendance} leaveRequests={leaveRequests} onAddEmployee={addEmployee} busy={busy} isAdmin={isAdmin} />}</section></div>}
  </>;
}

function SetupScreen() { return <div className="setup-page"><Brand/><div className="setup-card"><h1>Connect your Supabase project</h1><p>Add your project URL and publishable/anon key to the local <code>.env</code> file. Never add a service-role key to frontend code.</p><pre>VITE_SUPABASE_URL=https://YOUR-PROJECT.supabase.co{`\n`}VITE_SUPABASE_ANON_KEY=YOUR_PUBLIC_KEY</pre><p>Then restart the Vite development server.</p></div></div>; }
function Header({ onLogin, onRegister, user, onLogout, onRegisterCompany, onWorkspace }) { return <header className="top-header"><div className="header-inner"><a href="#" onClick={e=>{e.preventDefault();onWorkspace?.();}}><Brand/></a><nav>{user ? <><span className="user-email">{user.email}</span><button className="btn btn-outline" onClick={onRegisterCompany}>Register company</button><button className="btn" onClick={onLogout}><LogOut size={15}/> Sign out</button></> : <><a href="#features">Features</a><a href="#pricing">Pricing</a><button className="btn btn-outline" onClick={onLogin}>Login</button><button className="btn" onClick={onRegister}>Get started</button></>}</nav></div></header>; }
function Footer() { return <footer className="footer">© {new Date().getFullYear()} Roottoo People360 · People. Process. Performance. · Powered by Roottoo Innovation</footer>; }
function Landing({ onLogin, onRegister }) { return <><section className="hero"><div className="hero-copy"><div className="eyebrow">A GLOBAL-READY HRMS PLATFORM</div><h1>People. Process.<br/><span>Performance.</span></h1><p>Bring employee records, attendance, leave, payroll and people operations together in one connected workspace.</p><div className="hero-actions"><button className="btn btn-large" onClick={onRegister}>Register your company <Plus size={17}/></button><button className="btn btn-outline btn-large" onClick={onLogin}>Sign in</button></div><div className="trust-line"><ShieldCheck size={16}/> Private company workspaces · Company-specific branding · Role-based access</div></div><div className="hero-card"><div className="hero-card-top"><Brand/><span className="live-dot">● Workspace overview</span></div><div className="mini-stats"><div><small>Employees</small><b>248</b><span>People records</span></div><div><small>Attendance</small><b>94%</b><span>Today's overview</span></div><div><small>Leave requests</small><b>12</b><span>Awaiting review</span></div><div><small>Payroll</small><b>Ready</b><span>Monthly workflow</span></div></div><div className="progress-card"><b>One place for people operations</b><div className="progress-track"><i/></div><small>HR visibility across your organization</small></div></div></section><section className="section" id="features"><div className="section-heading"><div className="eyebrow">PEOPLE OPERATIONS, CONNECTED</div><h2>Everything HR needs in one place</h2><p>Start with a secure company workspace and expand as your organization grows.</p></div><div className="feature-grid">{[[Users,'Employee management','Employee records, departments and onboarding.'],[Clock3,'Attendance','Daily attendance, check-in and check-out.'],[CalendarDays,'Leave management','Leave policies, requests and approvals.'],[Wallet,'Payroll workspace','Salary records, deductions and payslip workflows.'],[FileText,'Documents','Private company and employee document storage.'],[Activity,'Reports','Operational insights and HR reporting.']].map(([Icon,title,desc])=><article className="feature-card" key={title}><div className="feature-icon"><Icon/></div><h3>{title}</h3><p>{desc}</p></article>)}</div></section><section className="section pricing-section" id="pricing"><div className="section-heading"><div className="eyebrow">PAID SUBSCRIPTIONS</div><h2>Plans for growing teams</h2><p>Subscription activation is performed after payment verification by the platform administrator.</p></div><div className="pricing-grid">{plans.map(p=><div className="price-card" key={p.id}><h3>{p.name}</h3><b>{p.price}</b><p>{p.limit}</p><button className="btn btn-outline" onClick={onRegister}>Request company access</button></div>)}</div></section><section className="cta-band"><h2>Your company. Your logo. Your HR workspace.</h2><p>Roottoo People360 — Powered by Roottoo Innovation.</p><button className="btn btn-white" onClick={onRegister}>Get started</button></section></>; }
function AuthCard({ mode, onSubmit, onSwitch, busy, error, message }) { const [name,setName]=useState(''); const [email,setEmail]=useState(''); const [password,setPassword]=useState(''); return <div className="auth-wrap"><div className="auth-panel"><div className="auth-intro"><Brand light/><h1>{mode==='login'?'Welcome back':'Create your People360 account'}</h1><p>Secure access to your company HR workspace.</p><div className="auth-endorsement">People. Process. Performance.<br/><small>Powered by Roottoo Innovation</small></div></div><form className="auth-form" onSubmit={e=>{e.preventDefault();mode==='login'?onSubmit(email,password):onSubmit(name,email,password);}}><div className="eyebrow">{mode==='login'?'ACCOUNT LOGIN':'NEW ACCOUNT'}</div><h2>{mode==='login'?'Sign in':'Create account'}</h2>{mode==='signup'&&<Field label="Full name" value={name} onChange={e=>setName(e.target.value)} required placeholder="Your full name"/>}<Field label="Work email" type="email" value={email} onChange={e=>setEmail(e.target.value)} required placeholder="you@company.com"/><Field label="Password" type="password" minLength="8" value={password} onChange={e=>setPassword(e.target.value)} required placeholder="At least 8 characters"/>{error&&<Notice type="error">{error}</Notice>}{message&&<Notice>{message}</Notice>}<button className="btn full" disabled={busy}>{busy?'Please wait…':mode==='login'?'Sign in':'Create account'}</button><p className="switch-auth">{mode==='login'?"Don't have an account?":"Already registered?"} <button type="button" onClick={onSwitch}>{mode==='login'?'Create account':'Sign in'}</button></p><p className="tiny-note">Company access requires Roottoo approval and an active paid subscription.</p></form></div></div>; }
function CompanyRegistration({ onSubmit, busy, error }) { const [f,setF]=useState({legalName:'',displayName:'',slug:'',email:'',phone:'',website:'',gstin:''}); const change=(k,v)=>setF(x=>({...x,[k]:v})); return <div className="form-page"><div className="form-card"><div className="eyebrow">COMPANY ONBOARDING</div><h1>Register your company</h1><p>Your request will be reviewed by Roottoo Innovation. Company workspace access is enabled after approval and paid subscription activation.</p><form onSubmit={e=>{e.preventDefault();onSubmit(f);}}><Field label="Legal company name" value={f.legalName} onChange={e=>change('legalName',e.target.value)} required/><Field label="Display name" value={f.displayName} onChange={e=>change('displayName',e.target.value)} required/><Field label="Workspace URL slug" value={f.slug} onChange={e=>change('slug',e.target.value.toLowerCase().replace(/[^a-z0-9-]/g,''))} required placeholder="your-company"/><div className="slug-preview">people360.roottooinnovation.com/{f.slug||'your-company'}</div><Field label="Company email" type="email" value={f.email} onChange={e=>change('email',e.target.value)} required/><Field label="Phone" value={f.phone} onChange={e=>change('phone',e.target.value)}/><Field label="Website" value={f.website} onChange={e=>change('website',e.target.value)} placeholder="https://"/><Field label="GSTIN (optional)" value={f.gstin} onChange={e=>change('gstin',e.target.value.toUpperCase())}/>{error&&<Notice type="error">{error}</Notice>}<button className="btn full" disabled={busy}>{busy?'Submitting…':'Submit for Roottoo approval'}</button></form></div></div>; }
function AdminPanel({ companies, plans, busy, onApprove, onActivateSubscription }) { return <><div className="page-heading"><div><div className="eyebrow">ROOTTOO PLATFORM CONTROL</div><h1>Super Admin</h1><p>Review company registrations and activate paid workspaces after payment verification.</p></div><div className="admin-tag"><ShieldCheck/> Platform administrator</div></div><div className="stats-grid"><Stat icon={Building2} label="Registered companies" value={companies.length}/><Stat icon={CheckCircle2} label="Approved" value={companies.filter(c=>c.status==='approved').length}/><Stat icon={Clock3} label="Pending review" value={companies.filter(c=>c.status==='pending').length}/><Stat icon={CircleDollarSign} label="Paid activation" value="Manual"/></div><div className="panel"><div className="panel-head"><h2>Company registrations</h2><span>{companies.length} total</span></div>{companies.length===0?<Empty>No company registrations yet.</Empty>:<div className="table-wrap"><table><thead><tr><th>Company</th><th>Workspace</th><th>Status</th><th>Actions</th></tr></thead><tbody>{companies.map(c=><tr key={c.id}><td><b>{c.display_name}</b><small>{c.legal_name}</small></td><td>{c.slug}</td><td><Status value={c.status}/></td><td className="action-cell">{c.status==='pending'&&<button className="btn btn-small" disabled={busy} onClick={()=>{if(window.confirm('Approve this company and activate its first Company Owner?'))onApprove(c.id);}}>Approve &amp; assign owner</button>}<select aria-label="Paid plan" defaultValue="starter" id={`plan-${c.id}`}><option value="starter">Starter</option><option value="growth">Growth</option><option value="business">Business</option><option value="enterprise">Enterprise</option></select><button className="btn btn-small" disabled={busy||c.status!=='approved'} onClick={()=>{const plan=document.getElementById(`plan-${c.id}`).value;if(window.confirm('Confirm payment has been received and verified before activating this paid subscription?'))onActivateSubscription(c.id,plan);}}>Activate paid plan</button></td></tr>)}</tbody></table></div>}<Notice>Do not activate a paid subscription until payment has been independently verified. Payment gateway integration is not included in this foundation release.</Notice></div></>; }
function Stat({ icon:Icon,label,value }) { return <div className="stat-card"><div className="stat-icon"><Icon size={19}/></div><small>{label}</small><b>{value}</b></div>; }
function Status({ value }) { return <span className={`status ${value}`}>{value}</span>; }
function Empty({ children }) { return <div className="empty">{children}</div>; }
function Workspace({ memberships, selectedCompany, setSelectedCompany, employees, attendance, leaveRequests, onAddEmployee, busy, isAdmin }) { const activeMembership=memberships.find(m=>m.companies?.id===selectedCompany?.id); const pending=memberships.filter(m=>m.status!=='active'||m.companies?.status!=='approved'); const canManage=['owner','hr_admin'].includes(activeMembership?.role); const [showAdd,setShowAdd]=useState(false); const [f,setF]=useState({code:'',firstName:'',lastName:'',email:'',joining:'',type:'full_time'}); const present=attendance.filter(a=>a.work_date===new Date().toISOString().slice(0,10)&&a.status==='present').length; return <><div className="page-heading"><div><div className="eyebrow">COMPANY WORKSPACE</div><h1>{selectedCompany?.display_name||'Welcome to People360'}</h1><p>{selectedCompany?'Your company HR overview.':'Register a company or wait for Roottoo to approve your request.'}</p></div>{selectedCompany&&<div className="company-switch"><Building2 size={17}/><select value={selectedCompany.id} onChange={e=>setSelectedCompany(memberships.find(m=>m.company_id===e.target.value)?.companies)}>{memberships.filter(m=>m.status==='active'&&m.companies?.status==='approved').map(m=><option key={m.company_id} value={m.company_id}>{m.companies.display_name}</option>)}</select></div>}</div>{pending.length>0&&<div className="panel"><h2>Registration status</h2>{pending.map(m=><div className="pending-row" key={m.id}><div><b>{m.companies?.display_name}</b><p>Company: {m.companies?.status} · Your access: {m.status}</p></div><Status value={m.status==='active'?m.companies?.status||'pending':'pending'}/></div>)}<Notice>Company workspace access requires company approval, active owner membership and a verified paid subscription. Contact Roottoo Innovation for onboarding and billing.</Notice></div>}{selectedCompany?<><div className="stats-grid"><Stat icon={Users} label="Employees" value={employees.length}/><Stat icon={Clock3} label="Present today" value={present}/><Stat icon={CalendarDays} label="Leave requests" value={leaveRequests.filter(l=>l.status==='pending').length}/><Stat icon={Wallet} label="Payroll" value="Setup needed"/></div><div className="panel"><div className="panel-head"><h2>Employee directory</h2>{canManage&&<button className="btn btn-small" onClick={()=>setShowAdd(!showAdd)}><Plus size={15}/> Add employee</button>}</div>{showAdd&&<form className="inline-form" onSubmit={e=>{e.preventDefault();onAddEmployee(f);setShowAdd(false);setF({code:'',firstName:'',lastName:'',email:'',joining:'',type:'full_time'});}}><input placeholder="Employee ID" required value={f.code} onChange={e=>setF({...f,code:e.target.value})}/><input placeholder="First name" required value={f.firstName} onChange={e=>setF({...f,firstName:e.target.value})}/><input placeholder="Last name" value={f.lastName} onChange={e=>setF({...f,lastName:e.target.value})}/><input type="email" placeholder="Work email" value={f.email} onChange={e=>setF({...f,email:e.target.value})}/><input type="date" aria-label="Joining date" value={f.joining} onChange={e=>setF({...f,joining:e.target.value})}/><button className="btn" disabled={busy}>Save employee</button></form>}{employees.length===0?<Empty>No employees yet. {canManage?'Add your first employee to begin.':'Your HR team will add employee records.'}</Empty>:<div className="table-wrap"><table><thead><tr><th>Employee ID</th><th>Name</th><th>Work email</th><th>Status</th></tr></thead><tbody>{employees.map(e=><tr key={e.id}><td>{e.employee_code}</td><td>{e.first_name} {e.last_name||''}</td><td>{e.work_email||'—'}</td><td><Status value={e.employment_status}/></td></tr>)}</tbody></table></div>}</div><div className="two-col"><div className="panel"><h2>Recent attendance</h2>{attendance.slice(0,5).map(a=><div className="list-row" key={a.id}><span>{a.work_date}</span><Status value={a.status}/></div>)}{attendance.length===0&&<Empty>No attendance records yet.</Empty>}</div><div className="panel"><h2>Leave requests</h2>{leaveRequests.slice(0,5).map(l=><div className="list-row" key={l.id}><span>{l.start_date} – {l.end_date}</span><Status value={l.status}/></div>)}{leaveRequests.length===0&&<Empty>No leave requests yet.</Empty>}</div></div></>:<div className="panel welcome-panel"><Building2 size={36}/><h2>Your HR workspace will appear here</h2><p>Submit your company registration. Roottoo will review it and activate access after payment confirmation.</p></div>}</>; }
