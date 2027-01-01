export type EpochEntryResult=Readonly<{status:'ready'|'present'|'unknown'|'busy'}>;
export function createEpochEntryBrowser(options?:{fetcher?:typeof fetch}):Readonly<{
 prepareFirst():Promise<EpochEntryResult>;
 rotate():Promise<EpochEntryResult>;
 recoverUnused():Promise<EpochEntryResult>;
}>;
