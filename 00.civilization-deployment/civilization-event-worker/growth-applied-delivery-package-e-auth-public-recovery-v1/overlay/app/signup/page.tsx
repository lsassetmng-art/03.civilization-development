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
import type {DocumentsView,Unavailable} from '@/lib/auth-browser-client.mjs';
import {authOwnerNavigation} from '@/lib/auth-owner-navigation.mjs';
import type {AuthNavigation} from '@/lib/auth-owner-navigation.mjs';
export default function SignupPage(){
 const context=usePortalContext(),locale=context.languageCode,ja=locale==='ja';
 const client=useRef<ReturnType<typeof createAuthScreenClient>|null>(null),initial=useRef<Promise<{session:ScreenSession;documents:DocumentsView|Unavailable|null}>|null>(null),lock=useRef(false);
 const [view,setView]=useState<ScreenSession|null>(null),[entry,setEntry]=useState<ScreenEntry|null>(null),[docs,setDocs]=useState<DocumentsView|Unavailable|null>(null),[nav,setNav]=useState<AuthNavigation|null>(null);
 const [initialReady,setInitialReady]=useState(false),[busy,setBusy]=useState(false),[notice,setNotice]=useState(''),[done,setDone]=useState(false),[oauthPending,setOAuthPending]=useState(false);
 function getClient(){return client.current??=createAuthScreenClient()}
 async function load(){const c=getClient(),session=await c.readSession();return {session,documents:session.status==='anonymous'?await c.readDocuments():null}}
 useEffect(()=>{let live=true;initial.current??=load();void initial.current.then(r=>{if(live){setView(r.session);setDocs(r.documents);setInitialReady(true)}});return()=>{live=false}},[]);
 useEffect(()=>{setNav(authOwnerNavigation(window.location.search,locale))},[locale]);
 async function run(action:()=>Promise<void>){if(lock.current||oauthPending)return;lock.current=true;setBusy(true);try{await action()}catch{setView(null);setEntry(null);setDocs(null);setNotice('unknown')}finally{lock.current=false;setBusy(false)}}
 function refresh(){if(done||!initialReady)return;void run(async()=>{setEntry(null);const r=await load();setView(r.session);setDocs(r.documents);setNotice('')})}
 function prepare(action:EntryAction){if(done||view?.status!=='anonymous'||nav?.status!=='ready')return;void run(async()=>{setEntry(await getClient()[action]());setNotice('')})}
 function submit(event:FormEvent<HTMLFormElement>){event.preventDefault();if(lock.current||done||view?.status!=='anonymous'||docs?.status!=='documents'||nav?.status!=='ready'||!entryPrepared(entry))return;const form=event.currentTarget,data=new FormData(form),input={loginIdentifier:String(data.get('loginIdentifier')??''),displayName:String(data.get('displayName')??''),password:String(data.get('password')??''),passwordConfirmation:String(data.get('passwordConfirmation')??'')};const accepted=data.getAll('legal').map(String);form.reset();void run(async()=>{const result=await getClient().signup(docs,input,accepted);setView(null);setDocs(null);setEntry(null);setNotice(result.status==='rejected'?result.code:result.status);if(result.status==='accepted')setDone(true);else if(['unknown','reconciliation_required'].includes(result.status)){const current=await load();setView(current.session);setDocs(current.documents)}})}
 function recover(action:RecoveryAction){if(lock.current||oauthPending)return;void run(async()=>{const c=getClient();const r=action.kind==='unissued'?await c.recoverUnissued():action.kind==='password'?await c.recoverPassword(action.input):action.kind==='oauth'?await c.startRecoveryOAuth(action.provider,window.location.search,locale):await c.confirmRecoveryOAuth();setEntry(null);setNotice(r.status);if(action.kind==='oauth'&&['dispatched','unknown'].includes(r.status)){setOAuthPending(true);return}if(['fenced_no_issue','registered','recovered'].includes(r.status)){const current=await load();setView(current.session);setDocs(current.documents);if(r.status==='registered')setDone(true);}})}
 const messages:Record<string,string>=ja?{fenced_no_issue:'未発行操作の復旧が確定しました。入口の状態を確認してください。',registered:'本人確認済みの登録完了を確認しました。再登録は不要です。',recovered:'本人確認済みの復旧が完了しました。入口・セッションを確認してください。',proof_required:'登録受領の本人確認が必要です。パスワードまたは外部認証で確認してください。',denied:'復旧できませんでした。本人確認・対象を確認してください。',accepted:'登録が完了しました。ログイン画面で終了済み入口を更新してください。',unknown:'登録結果を確認できません。再送しません。',reconciliation_required:'未確定の登録・認証操作があります。新規操作は行いません。',AUTH_LEGAL_VERSION_CHANGED:'文書が更新されました。再取得して同意してください。',invalid:'入力・パスワード確認・文書同意を確認してください。',unavailable:'認証サービスを利用できません。',busy:'別の操作が実行中です。'}:{fenced_no_issue:'Unissued operation recovery confirmed. Check the entry.',registered:'Verified registration receipt confirmed. Do not register again.',recovered:'Verified recovery complete. Check the entry and session.',proof_required:'Verify identity to recover the registration receipt.',denied:'Recovery denied. Check identity and target.',accepted:'Registration complete. Renew the retired entry on the sign-in screen.',unknown:'Registration outcome unknown. Do not resend.',reconciliation_required:'An unresolved registration or authentication operation prevents a new operation.',AUTH_LEGAL_VERSION_CHANGED:'Documents changed. Read and accept the new versions.',invalid:'Check inputs, password confirmation and document consent.',unavailable:'Authentication unavailable.',busy:'Another operation is running.'};
 return <AppShell locale={locale}><div className="grid two"><section className="card" aria-busy={busy||oauthPending}><h1>{ja?'新規登録':'Register'}</h1>
 {nav?.status==='unsupported'&&<p role="alert">{ja?'元のOSから認証をやり直してください。':'Restart authentication from the originating OS.'}</p>}
 {view?.status==='reconciliation_required'&&<p role="alert">{messages.reconciliation_required}</p>}
 {!done&&view?.status==='reconciliation_required'&&nav?.status==='ready'&&<AuthRecoveryControls ja={ja} busy={busy||oauthPending} pending={view?.status==='reconciliation_required'} onAction={recover}/>} 
 {view?.status==='authenticated'&&<p>{ja?'ログイン済みです。ログイン画面からアカウントを確認してください。':'Already signed in. Check your account on the sign-in screen.'}</p>}
 {!done&&view?.status==='anonymous'&&nav?.status==='ready'&&<AuthEntryControls ja={ja} busy={busy} entry={entry} onAction={prepare}/>}
 {!done&&view?.status==='anonymous'&&docs?.status==='documents'&&nav?.status==='ready'&&entryPrepared(entry)&&<form className="form" onSubmit={submit}><label>{ja?'表示名':'Display name'}<input name="displayName" required maxLength={128} disabled={busy}/></label><label>Login ID<input name="loginIdentifier" autoComplete="username" required maxLength={128} disabled={busy}/></label><label>{ja?'パスワード（15文字以上）':'Password (15 characters or more)'}<input type="password" name="password" autoComplete="new-password" required minLength={15} maxLength={1024} disabled={busy}/></label><label>{ja?'パスワード確認':'Confirm password'}<input type="password" name="passwordConfirmation" autoComplete="new-password" required minLength={15} maxLength={1024} disabled={busy}/></label>
 {docs.documents.map(doc=><fieldset key={doc.code+':'+doc.version}><legend>{doc.code} — {doc.version}</legend><pre style={{whiteSpace:'pre-wrap',overflowWrap:'anywhere',maxHeight:'18rem',overflowY:'auto'}}>{doc.content}</pre><label><input type="checkbox" name="legal" value={doc.code} required disabled={busy}/>{ja?'この文書に同意します':'I accept this document'}</label></fieldset>)}<button type="submit" disabled={busy}>{ja?'登録':'Register'}</button></form>}
 {!done&&<button type="button" disabled={busy||oauthPending||!initialReady} onClick={refresh}>{ja?'セッション・文書再確認':'Check session and documents'}</button>}
 {nav?.status==='ready'&&<a href={nav.login}>{ja?'ログインへ':'Go to sign in'}</a>}
 <p role="status" aria-live="polite">{notice&&(messages[notice]??(ja?'登録できませんでした。':'Registration rejected.'))}</p></section><HandoffPanel locale={locale} target={context}/></div></AppShell>;
}
