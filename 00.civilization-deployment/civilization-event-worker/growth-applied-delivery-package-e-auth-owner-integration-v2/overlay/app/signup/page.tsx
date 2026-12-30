"use client";
import {useEffect,useRef,useState} from "react";
import type {FormEvent} from "react";
import {AppShell} from "@/components/AppShell";
import {HandoffPanel} from "@/components/HandoffPanel";
import {usePortalContext} from "@/components/usePortalContext";
import {createAuthBrowserClient} from "@/lib/auth-browser-client.mjs";
import type {DocumentsView,Unavailable} from "@/lib/auth-browser-client.mjs";
import {authOwnerNavigation} from "@/lib/auth-owner-navigation.mjs";
import type {AuthNavigation} from "@/lib/auth-owner-navigation.mjs";
export default function SignupPage(){
 const context=usePortalContext(),locale=context.languageCode,ja=locale==='ja';
 const client=useRef<ReturnType<typeof createAuthBrowserClient>|null>(null),initial=useRef<Promise<DocumentsView|Unavailable>|null>(null),lock=useRef(false);
 const [docs,setDocs]=useState<DocumentsView|Unavailable|null>(null),[nav,setNav]=useState<AuthNavigation|null>(null);
 const [initialReady,setInitialReady]=useState(false);
 const [busy,setBusy]=useState(false),[notice,setNotice]=useState(''),[done,setDone]=useState(false),[uncertain,setUncertain]=useState(false);
 function getClient(){return client.current??=createAuthBrowserClient();}
 useEffect(()=>{let live=true;initial.current??=getClient().readDocuments();void initial.current.then(v=>{if(live){setDocs(v);setInitialReady(true);}});return()=>{live=false;};},[]);
 useEffect(()=>{setNav(authOwnerNavigation(window.location.search,locale));},[locale]);
 async function run(action:()=>Promise<void>){if(lock.current)return;lock.current=true;setBusy(true);try{await action();}catch{setDocs(null);setUncertain(true);setNotice('unknown');}finally{lock.current=false;setBusy(false);}}
 function submit(event:FormEvent<HTMLFormElement>){event.preventDefault();if(lock.current||done||uncertain||docs?.status!=='documents'||nav?.status!=='ready')return;
  const form=event.currentTarget,data=new FormData(form),input={loginIdentifier:String(data.get('loginIdentifier')??''),displayName:String(data.get('displayName')??''),password:String(data.get('password')??''),passwordConfirmation:String(data.get('passwordConfirmation')??'')};
  const accepted=data.getAll('legal').map(String);form.reset();void run(async()=>{const result=await getClient().signup(docs,input,accepted);setDocs(null);setNotice(result.status==='rejected'?result.code:result.status);if(result.status==='accepted')setDone(true);if(result.status==='unknown')setUncertain(true);});
 }
 function refresh(){if(done||uncertain||!initialReady)return;void run(async()=>{setDocs(await getClient().readDocuments());setNotice('');});}
 const messages:Record<string,string>=ja?{accepted:'登録が完了しました。ログインしてください。',unknown:'登録結果を確認できません。再送せず、ログインまたは正式な問い合わせ手順で確認してください。',AUTH_LEGAL_VERSION_CHANGED:'文書が更新されました。再取得して同意してください。',invalid:'入力・パスワード確認・文書同意を確認してください。'}:{accepted:'Registration complete. Sign in.',unknown:'Registration outcome unknown. Do not resend; check by signing in or contacting support.',AUTH_LEGAL_VERSION_CHANGED:'Documents changed. Read and accept the new versions.',invalid:'Check inputs, password confirmation and document consent.'};
 return <AppShell locale={locale}><div className="grid two"><section className="card" aria-busy={busy}><h1>{ja?'新規登録':'Register'}</h1>
 {nav?.status==='unsupported'&&<p role="alert">{ja?'元のOSから認証をやり直してください。':'Restart authentication from the originating OS.'}</p>}
 {!done&&!uncertain&&docs?.status==='documents'&&nav?.status==='ready'&&<form className="form" onSubmit={submit}>
 <label>{ja?'表示名':'Display name'}<input name="displayName" required maxLength={128} disabled={busy}/></label><label>Login ID<input name="loginIdentifier" autoComplete="username" required maxLength={128} disabled={busy}/></label>
 <label>{ja?'パスワード（15文字以上）':'Password (15 characters or more)'}<input type="password" name="password" autoComplete="new-password" required minLength={15} maxLength={1024} disabled={busy}/></label>
 <label>{ja?'パスワード確認':'Confirm password'}<input type="password" name="passwordConfirmation" autoComplete="new-password" required minLength={15} maxLength={1024} disabled={busy}/></label>
 {docs.documents.map(doc=><fieldset key={doc.code+':'+doc.version}><legend>{doc.code} — {doc.version}</legend><pre style={{whiteSpace:'pre-wrap',overflowWrap:'anywhere',maxHeight:'18rem',overflowY:'auto'}}>{doc.content}</pre><label><input type="checkbox" name="legal" value={doc.code} required disabled={busy}/>{ja?'この文書に同意します':'I accept this document'}</label></fieldset>)}
 <button type="submit" disabled={busy}>{ja?'登録':'Register'}</button></form>}
 {!done&&!uncertain&&<button type="button" disabled={busy||!initialReady} onClick={refresh}>{ja?'文書再取得':'Reload documents'}</button>}
 {nav?.status==='ready'&&<a href={nav.login}>{ja?'ログインへ':'Go to sign in'}</a>}
 <p role="status" aria-live="polite">{notice&&(messages[notice]??(ja?'登録できませんでした。':'Registration rejected.'))}</p>
 </section><HandoffPanel locale={locale} target={context}/></div></AppShell>;
}
