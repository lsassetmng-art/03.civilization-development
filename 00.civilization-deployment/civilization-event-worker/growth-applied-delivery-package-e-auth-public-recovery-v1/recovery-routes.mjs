export const root='/api/civilization/auth/recovery/';
export const routes=Object.freeze({[root+'password']:['POST','login'],[root+'unissued']:['POST','signup'],[root+'oauth/start']:['POST','oauth_start'],[root+'oauth/callback/google']:['GET','oauth_callback'],[root+'oauth/callback/yahoo']:['GET','oauth_callback'],[root+'oauth/result']:['POST','session']});
export const recoveryRoute=p=>Object.hasOwn(routes,p)?routes[p]:null;
