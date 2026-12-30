export type AuthNavigation = Readonly<{status:'unsupported'}> | Readonly<{status:'ready';destination:string;login:string;signup:string}>;
export function authOwnerNavigation(search:string,locale:'ja'|'en'):AuthNavigation;
