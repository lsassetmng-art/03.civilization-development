"use client";
import type {ScreenEntry} from '@/lib/auth-screen-client.mjs';
export type EntryAction='prepareFirst'|'rotate'|'recoverUnused';
export function entryPrepared(entry:ScreenEntry|null){return entry?.status==='ready';}
export function AuthEntryControls({ja,busy,entry,onAction}:{ja:boolean;busy:boolean;entry:ScreenEntry|null;onAction:(action:EntryAction)=>void}){
 const messages:Record<string,string>=ja?{ready:'認証入口の準備が完了しました。',present:'終了済みの入口です。新しい入口に更新してください。',blocked:'認証入口は利用できません。未確定操作の復旧またはセッション確認が必要です。',unknown:'入口の結果を確認できません。自動再送しません。',busy:'別の操作が実行中です。',unavailable:'認証入口を利用できません。',reconciliation_required:'未確定の認証操作があります。新しい操作を開始できません。'}:{ready:'Authentication entry prepared.',present:'This entry is retired. Renew it before authenticating.',blocked:'Entry unavailable. Reconcile the unresolved operation or check the session.',unknown:'Entry outcome unknown. No automatic retry.',busy:'Another operation is running.',unavailable:'Authentication entry unavailable.',reconciliation_required:'An unresolved authentication operation prevents a new operation.'};
 return <fieldset className="form"><legend>{ja?'認証入口':'Authentication entry'}</legend>
 <button type="button" disabled={busy} onClick={()=>onAction('prepareFirst')}>{ja?'入口を準備・確認':'Prepare or check entry'}</button>
 {entry?.status==='present'&&<button type="button" disabled={busy} onClick={()=>onAction('rotate')}>{ja?'終了済み入口を更新':'Renew retired entry'}</button>}
 {entry?.status==='unknown'&&<button type="button" disabled={busy} onClick={()=>onAction('recoverUnused')}>{ja?'未使用の初回入口を復旧':'Recover unused first entry'}</button>}
 <p role="status" aria-live="polite">{entry&&messages[entry.status]}</p></fieldset>;
}
