/**
 * Where Vivarium on the web runs. It is its own Pages project, built from its own (private) repository; its address is
 * from when it was called BookMaster. `BOOKMASTER_URL` points a local or preview run at another one.
 */
export const webOrigin = (env) => (env.BOOKMASTER_URL || "https://bookmaster.pages.dev").replace(/\/$/, "");
