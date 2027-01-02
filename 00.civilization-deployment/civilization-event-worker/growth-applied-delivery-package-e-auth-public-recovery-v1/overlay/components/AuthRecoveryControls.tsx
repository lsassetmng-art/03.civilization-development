"use client";
import type {FormEvent} from 'react';
export type RecoveryAction={kind:'unissued'}|{kind:'password';input:{loginIdentifier:string;password:string}}|{kind:'oauth';provider:'google'|'yahoo'}|{kind:'result'};
export function AuthRecoveryControls({ja,busy,pending,onAction}:{ja:boolean;busy:boolean;pending:boolean;onAction:(action:RecoveryAction)=>void}){
 function password(event:FormEvent<HTMLFormElement>){event.preventDefault();if(busy)return;const f=event.currentTarget,d=new FormData(f),input={loginIdentifier:String(d.get('loginIdentifier')??''),password:String(d.get('password')??'')};f.reset();onAction({kind:'password',input})}
 return <fieldset className="form"><legend>{ja?'認証操作の復旧':'Recover authentication operation'}</legend>
 <p>{ja?'未確定の操作を復旧します。ログインや登録の再送は行いません。':'Resolve an uncertain operation without resending sign-in or registration.'}</p>
 {pending&&<button type="button" disabled={busy} onClick={()=>onAction({kind:'unissued'})}>{ja?'未発行操作の確認・復旧':'Check and recover unissued operation'}</button>}
 <form className="form" onSubmit={password}><label>Login ID<input name="loginIdentifier" required maxLength={128} autoComplete="username" disabled={busy}/></label><label>{ja?'本人確認パスワード':'Verification password'}<input name="password" type="password" required maxLength={1024} autoComplete="current-password" disabled={busy}/></label><button type="submit" disabled={busy}>{ja?'本人確認して復旧':'Verify and recover'}</button></form>
 <button type="button" disabled={busy} onClick={()=>onAction({kind:'oauth',provider:'google'})}>{ja?'Googleで本人確認して復旧':'Recover with Google'}</button>
 <button type="button" disabled={busy} onClick={()=>onAction({kind:'oauth',provider:'yahoo'})}>{ja?'Yahoo! JAPANで本人確認して復旧':'Recover with Yahoo! JAPAN'}</button>
 <button type="button" disabled={busy} onClick={()=>onAction({kind:'result'})}>{ja?'外部認証の復旧結果を確認':'Check provider recovery result'}</button></fieldset>;
}
