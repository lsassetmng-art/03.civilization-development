"use client";
import {useEffect,useRef,useState} from "react";
import type {FormEvent} from "react";
import {AppShell} from "@/components/AppShell";
import {HandoffPanel} from "@/components/HandoffPanel";
import {usePortalContext} from "@/components/usePortalContext";
import {createAuthBrowserClient} from "@/lib/auth-browser-client.mjs";
import type {SessionView,Unavailable} from "@/lib/auth-browser-client.mjs";
import {authOwnerNavigation} from "@/lib/auth-owner-navigation.mjs";
import type {AuthNavigation} from "@/lib/auth-owner-navigation.mjs";

export default function LoginPage(){
 const context=usePortalContext(),locale=context.languageCode,ja=locale==='ja';
 const client=useRef<ReturnType<typeof createAuthBrowserClient>|null>(null);
 const initial=useRef<Promise<SessionView|Unavailable>|null>(null);
 const lock=useRef(false);
 const [view,setView]=useState<SessionView|Unavailable|null>(null);
 const [navigation,setNavigation]=useState<AuthNavigation|null>(null);
 const [initialReady,setInitialReady]=useState(false);
 const [busy,setBusy]=useState(false),[notice,setNotice]=useState('');
 function getClient(){return client.current??=createAuthBrowserClient();}
 useEffect(()=>{
  let live=true;
  initial.current??=getClient().readSession();
  void initial.current.then(v=>{if(live){setView(v);setInitialReady(true);}});
  return ()=>{live=false;};
 },[]);
 useEffect(()=>{setNavigation(authOwnerNavigation(window.location.search,locale));},[locale]);
 async function run(action:()=>Promise<void>){
  if(lock.current)return;lock.current=true;setBusy(true);
  try{await action();}catch{setView(null);setNotice('unavailable');}finally{lock.current=false;setBusy(false);}
 }
 async function refresh(){if(!initialReady)return;await run(async()=>{setView(await getClient().readSession());setNotice('');});}
 function login(event:FormEvent<HTMLFormElement>){
  event.preventDefault();if(lock.current||view?.status!=='anonymous'||navigation?.status!=='ready')return;
  const form=event.currentTarget,data=new FormData(form);
  const input={loginIdentifier:String(data.get('loginIdentifier')??''),password:String(data.get('password')??'')};
  form.reset();void run(async()=>{
   const result=await getClient().login(view,input);setView(null);
   setNotice(result.status==='rejected'?result.code:result.status);
   if(result.status==='accepted')setView(await getClient().readSession());
  });
 }
 function logout(){if(lock.current||view?.status!=='authenticated')return;void run(async()=>{
  const result=await getClient().logout(view);setView(null);setNotice(result.status==='rejected'?result.code:result.status);
  if(result.status==='accepted')setView(await getClient().readSession());
 });}
 function proceed(){if(lock.current||view?.status!=='authenticated'||navigation?.status!=='ready')return;const expected=view.identity.civilizationId;
  if(navigation.destination.startsWith('/api/civilization/auth/continue?')){
   const revision=getClient().handoffRevision(view);
   if(!revision){setNotice('AUTH_SESSION_REPLACED');return;}
   lock.current=true;setBusy(true);
   window.location.assign(navigation.destination+'&session_revision='+encodeURIComponent(revision));return;
  }
  void run(async()=>{const current=await getClient().readSession();setView(current);
   if(current.status==='authenticated'&&current.identity.civilizationId===expected)window.location.assign(navigation.destination);
   else setNotice('AUTH_SESSION_REPLACED');});
 }
 const messages:Record<string,string>=ja?{unknown:'応答を確認できません。自動再送しません。セッションを確認してください。',accepted:'処理を受理しました。',AUTH_SESSION_REPLACED:'セッションが変わりました。再確認してください。',AUTH_LOGIN_DENIED:'ログインIDまたはパスワードを確認してください。',AUTH_ATTEMPT_LIMITED:'試行回数の上限に達しました。',unavailable:'認証サービスを利用できません。',invalid:'入力を確認してください。'}:{unknown:'Outcome unknown. Check the session; no automatic retry.',accepted:'Request accepted.',AUTH_SESSION_REPLACED:'Session changed. Check again.',AUTH_LOGIN_DENIED:'Check login ID and password.',AUTH_ATTEMPT_LIMITED:'Attempt limit reached.',unavailable:'Authentication unavailable.',invalid:'Check the input.'};
 return <AppShell locale={locale}><div className="grid two"><section className="card" aria-busy={busy}>
  <h1>{ja?'ログイン':'Sign in'}</h1>
  {navigation?.status==='unsupported'&&<p role="alert">{ja?'この遷移は正式な認証契約の対象外です。元のOSからやり直してください。':'Unsupported continuation. Restart from the originating OS.'}</p>}
  {view?.status==='anonymous'&&navigation?.status==='ready'&&<form className="form" onSubmit={login}>
    <label>Login ID<input name="loginIdentifier" autoComplete="username" required maxLength={128} disabled={busy}/></label>
    <label>{ja?'パスワード':'Password'}<input name="password" type="password" autoComplete="current-password" required maxLength={1024} disabled={busy}/></label>
    <button disabled={busy} type="submit">{ja?'ログイン':'Sign in'}</button><a href={navigation.signup}>{ja?'新規登録':'Register'}</a>
  </form>}
  {view?.status==='authenticated'&&<div className="form"><p>{view.identity.displayName}</p><p>{view.identity.civilizationId}</p>
    {navigation?.status==='ready'&&<button type="button" disabled={busy} onClick={proceed}>{ja?'このアカウントで続ける':'Continue with this account'}</button>}
    <button type="button" disabled={busy} onClick={logout}>{ja?'ログアウト':'Sign out'}</button></div>}
  {view?.status!=='authenticated'&&view?.status!=='anonymous'&&<p>{ja?'セッション確認が必要です。':'Session check required.'}</p>}
  <button type="button" disabled={busy||!initialReady} onClick={()=>void refresh()}>{ja?'セッション再確認':'Check session'}</button>
  <p role="status" aria-live="polite">{notice&&(messages[notice]??(ja?'処理できませんでした。再確認してください。':'Request rejected. Check again.'))}</p>
 </section><HandoffPanel locale={locale} target={context}/></div></AppShell>;
}
