"use client";
import {useEffect,useRef,useState} from 'react';
import type {FormEvent} from 'react';
import {AppShell} from '@/components/AppShell';
import {HandoffPanel} from '@/components/HandoffPanel';
import {usePortalContext} from '@/components/usePortalContext';
import {AuthRecoveryControls} from '@/components/AuthRecoveryControls';
import type {RecoveryAction} from '@/components/AuthRecoveryControls';
import {AuthEntryControls,entryPrepared} from '@/components/AuthEntryControls';
import type {EntryAction} from '@/components/AuthEntryControls';
import {createAuthScreenClient} from '@/lib/auth-screen-client.mjs';
import type {ScreenSession,ScreenEntry} from '@/lib/auth-screen-client.mjs';
import {authOwnerNavigation} from '@/lib/auth-owner-navigation.mjs';
import type {AuthNavigation} from '@/lib/auth-owner-navigation.mjs';
export default function LoginPage(){
 const context=usePortalContext(),locale=context.languageCode,ja=locale==='ja';
 const client=useRef<ReturnType<typeof createAuthScreenClient>|null>(null),initial=useRef<Promise<ScreenSession>|null>(null),lock=useRef(false);
 const [view,setView]=useState<ScreenSession|null>(null),[entry,setEntry]=useState<ScreenEntry|null>(null),[navigation,setNavigation]=useState<AuthNavigation|null>(null);
 const [initialReady,setInitialReady]=useState(false),[busy,setBusy]=useState(false),[notice,setNotice]=useState(''),[oauthPending,setOAuthPending]=useState(false);
 function getClient(){return client.current??=createAuthScreenClient();}
 useEffect(()=>{let live=true;initial.current??=getClient().readSession();void initial.current.then(v=>{if(live){setView(v);setInitialReady(true)}});return()=>{live=false}},[]);
 useEffect(()=>{setNavigation(authOwnerNavigation(window.location.search,locale))},[locale]);
 async function run(action:()=>Promise<void>){if(lock.current||oauthPending)return;lock.current=true;setBusy(true);try{await action()}catch{setView(null);setEntry(null);setNotice('unavailable')}finally{lock.current=false;setBusy(false)}}
 async function refresh(){if(!initialReady)return;await run(async()=>{setEntry(null);setView(await getClient().readSession());setNotice('')})}
 function prepare(action:EntryAction){if(view?.status!=='anonymous'||navigation?.status!=='ready')return;void run(async()=>{setEntry(await getClient()[action]());setNotice('')})}
 function login(event:FormEvent<HTMLFormElement>){event.preventDefault();if(lock.current||view?.status!=='anonymous'||navigation?.status!=='ready'||!entryPrepared(entry))return;const form=event.currentTarget,data=new FormData(form),input={loginIdentifier:String(data.get('loginIdentifier')??''),password:String(data.get('password')??'')};form.reset();void run(async()=>{const r=await getClient().login(view,input);setEntry(null);setView(null);setNotice(r.status==='rejected'?r.code:r.status);if(['accepted','unknown','reconciliation_required'].includes(r.status))setView(await getClient().readSession())})}
 function logout(){if(lock.current||view?.status!=='authenticated')return;void run(async()=>{const r=await getClient().logout(view);setView(null);setEntry(null);setNotice(r.status==='rejected'?r.code:r.status);if(r.status==='accepted')setView(await getClient().readSession())})}
 function oauth(provider:'google'|'yahoo'){if(view?.status!=='anonymous'||navigation?.status!=='ready'||!entryPrepared(entry))return;void run(async()=>{const r=await getClient().startOAuth(provider,window.location.search,locale);setNotice(r.status);if(r.status==='dispatched'||r.status==='unknown'){setOAuthPending(true);setEntry(null)}})}
 function proceed(){if(lock.current||view?.status!=='authenticated'||navigation?.status!=='ready')return;const expected=view.identity.civilizationId;
  if(navigation.destination.startsWith('/api/civilization/auth/continue?')){const revision=getClient().handoffRevision(view);if(!revision){setNotice('AUTH_SESSION_REPLACED');return}lock.current=true;setBusy(true);window.location.assign(navigation.destination+'&session_revision='+encodeURIComponent(revision));return}
  void run(async()=>{const current=await getClient().readSession();setView(current);if(current.status==='authenticated'&&current.identity.civilizationId===expected)window.location.assign(navigation.destination);else setNotice('AUTH_SESSION_REPLACED')})}
 function recover(action:RecoveryAction){if(lock.current||oauthPending)return;void run(async()=>{const c=getClient();const r=action.kind==='unissued'?await c.recoverUnissued():action.kind==='password'?await c.recoverPassword(action.input):action.kind==='oauth'?await c.startRecoveryOAuth(action.provider,window.location.search,locale):await c.confirmRecoveryOAuth();setEntry(null);setNotice(r.status);if(action.kind==='oauth'&&['dispatched','unknown'].includes(r.status)){setOAuthPending(true);return}if(['fenced_no_issue','registered','recovered'].includes(r.status)){setView(await c.readSession());}})}
 const messages:Record<string,string>=ja?{fenced_no_issue:'未発行操作の復旧が確定しました。入口の状態を確認してください。',registered:'本人確認済みの登録完了を確認しました。再登録は不要です。',recovered:'本人確認済みの復旧が完了しました。入口・セッションを確認してください。',proof_required:'登録受領の本人確認が必要です。パスワードまたは外部認証で確認してください。',denied:'復旧できませんでした。本人確認・対象を確認してください。',unknown:'結果不明です。自動再送しません。セッションを確認してください。',reconciliation_required:'未確定操作が残っています。再送・入口更新は行いません。',accepted:'処理を受理しました。',dispatched:'外部認証へ移動します。',AUTH_SESSION_REPLACED:'セッションが変わりました。再確認してください。',AUTH_LOGIN_DENIED:'ログインIDまたはパスワードを確認してください。',AUTH_ATTEMPT_LIMITED:'試行回数の上限に達しました。',unavailable:'認証サービスを利用できません。',invalid:'入力を確認してください。',busy:'別の操作が実行中です。'}:{fenced_no_issue:'Unissued operation recovery confirmed. Check the entry.',registered:'Verified registration receipt confirmed. Do not register again.',recovered:'Verified recovery complete. Check the entry and session.',proof_required:'Verify identity to recover the registration receipt.',denied:'Recovery denied. Check identity and target.',unknown:'Outcome unknown. Check the session; no automatic retry.',reconciliation_required:'An unresolved operation remains. No retry or entry renewal.',accepted:'Request accepted.',dispatched:'Continuing to the provider.',AUTH_SESSION_REPLACED:'Session changed. Check again.',AUTH_LOGIN_DENIED:'Check login ID and password.',AUTH_ATTEMPT_LIMITED:'Attempt limit reached.',unavailable:'Authentication unavailable.',invalid:'Check the input.',busy:'Another operation is running.'};
 const disabled=busy||oauthPending;
 return <AppShell locale={locale}><div className="grid two"><section className="card" aria-busy={disabled}><h1>{ja?'ログイン':'Sign in'}</h1>
 {navigation?.status==='unsupported'&&<p role="alert">{ja?'この遷移は正式な認証契約の対象外です。元のOSからやり直してください。':'Unsupported continuation. Restart from the originating OS.'}</p>}
 {view?.status==='reconciliation_required'&&<p role="alert">{messages.reconciliation_required}</p>}
 {(view?.status==='reconciliation_required'||view?.status==='anonymous')&&navigation?.status==='ready'&&<AuthRecoveryControls ja={ja} busy={busy||oauthPending} pending={view?.status==='reconciliation_required'} onAction={recover}/>} 
 {view?.status==='anonymous'&&navigation?.status==='ready'&&<><AuthEntryControls ja={ja} busy={disabled} entry={entry} onAction={prepare}/>
 {entryPrepared(entry)&&!oauthPending&&<><form className="form" onSubmit={login}><label>Login ID<input name="loginIdentifier" autoComplete="username" required maxLength={128} disabled={disabled}/></label><label>{ja?'パスワード':'Password'}<input name="password" type="password" autoComplete="current-password" required maxLength={1024} disabled={disabled}/></label><button disabled={disabled} type="submit">{ja?'ログイン':'Sign in'}</button></form>
 <button type="button" disabled={disabled} onClick={()=>oauth('google')}>Google</button><button type="button" disabled={disabled} onClick={()=>oauth('yahoo')}>Yahoo! JAPAN</button></>}
 {!oauthPending&&<a href={navigation.signup}>{ja?'新規登録':'Register'}</a>}</>}
 {view?.status==='authenticated'&&<div className="form"><p>{view.identity.displayName}</p><p>{view.identity.civilizationId}</p>{navigation?.status==='ready'&&<button type="button" disabled={disabled} onClick={proceed}>{ja?'このアカウントで続ける':'Continue with this account'}</button>}<button type="button" disabled={disabled} onClick={logout}>{ja?'ログアウト':'Sign out'}</button></div>}
 {view?.status!=='authenticated'&&view?.status!=='anonymous'&&view?.status!=='reconciliation_required'&&<p>{ja?'セッション確認が必要です。':'Session check required.'}</p>}
 <button type="button" disabled={disabled||!initialReady} onClick={()=>void refresh()}>{ja?'セッション再確認':'Check session'}</button><p role="status" aria-live="polite">{notice&&(messages[notice]??(ja?'処理できませんでした。再確認してください。':'Request rejected. Check again.'))}</p></section><HandoffPanel locale={locale} target={context}/></div></AppShell>;
}
