import { Controller, Get, Header, Inject } from '@nestjs/common';

import { APP_CONFIG, type AppConfig } from '../config/app-config.js';

const effectiveDate = '21 September 2026';

function page(title: string, body: string, options: { script?: string } = {}) {
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <meta name="color-scheme" content="dark">
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self' https://identitytoolkit.googleapis.com; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'">
  <title>${title} | TOBY TV</title>
  <style>
    :root{font-family:Inter,system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;color:#f5f8ff;background:#020817;line-height:1.6}
    *{box-sizing:border-box}body{margin:0;background:radial-gradient(circle at top,#07345a 0,#071225 32rem,#020817 70rem);min-height:100vh}
    main{width:min(760px,calc(100% - 32px));margin:auto;padding:48px 0 80px}header{margin-bottom:36px}.brand{color:#23a8ff;font-weight:800;letter-spacing:.16em}.eyebrow{color:#89a4c6;font-size:.82rem;text-transform:uppercase;letter-spacing:.12em}h1{font-size:clamp(2rem,6vw,3.5rem);line-height:1.08;margin:.35rem 0 1rem}h2{margin-top:2rem;color:#dceaff}p,li{color:#b8c7dd}a{color:#52b8ff}section{padding:24px;margin:18px 0;background:rgba(10,25,48,.78);border:1px solid rgba(91,151,214,.25);border-radius:18px}nav{display:flex;flex-wrap:wrap;gap:14px;margin-top:28px}label{display:block;margin:16px 0 6px;color:#dceaff;font-weight:650}input{width:100%;padding:14px;border-radius:10px;border:1px solid #456080;background:#071225;color:#fff;font:inherit}button{margin-top:18px;padding:13px 18px;border:0;border-radius:10px;background:#118be0;color:white;font:inherit;font-weight:750;cursor:pointer}button[disabled]{opacity:.55;cursor:wait}.secondary{background:#17263f}.check{display:flex;gap:10px;align-items:flex-start}.check input{width:auto;margin-top:7px}.status{min-height:1.6em;margin-top:14px}.danger{color:#ffb7b7}.success{color:#8ee6b0}footer{margin-top:36px;color:#7890af;font-size:.9rem}
  </style>
</head>
<body><main><header><div class="brand">TOBY TV</div><div class="eyebrow">Public information</div><h1>${title}</h1><p>Effective ${effectiveDate}</p></header>${body}<nav><a href="/api/v1/legal/privacy">Privacy Policy</a><a href="/api/v1/legal/terms">Terms of Use</a><a href="/api/v1/legal/account-deletion">Account Deletion</a></nav><footer>These pages describe the current TOBY TV product and are not legal advice.</footer></main>${options.script ? `<script>${options.script}</script>` : ''}</body></html>`;
}

@Controller('legal')
export class LegalController {
  constructor(@Inject(APP_CONFIG) private readonly config: AppConfig) {}

  @Get('privacy')
  @Header('content-type', 'text/html; charset=utf-8')
  @Header('cache-control', 'public, max-age=3600')
  privacy() {
    return page(
      'Privacy Policy',
      `<section><h2>Information TOBY TV handles</h2><p>TOBY TV uses Firebase Authentication for account identity and verification. The service stores account and viewing-profile details, terms acceptance, My List, viewing progress, download-session metadata, comments and micro-review selections, private messages and message images, blocks, reports, moderation state, and in-app notifications when you use those features.</p></section>
<section><h2>How information is used</h2><p>Information is used to authenticate you, provide catalogue and protected playback, preserve viewing progress and preferences, enable viewer-to-viewer features, prevent abuse, moderate reports, operate downloads, and secure and maintain the service.</p></section>
<section><h2>Service providers</h2><p>Firebase provides authentication. Mux provides protected video processing and playback. Render and PostgreSQL host the application and its records. TOBY TV-owned object storage holds approved artwork, profile avatars, subtitles, and private message images. Each provider processes only the information needed for its role.</p></section>
<section><h2>Retention and deletion</h2><p>You can delete your account in the app or through the <a href="/api/v1/legal/account-deletion">browser deletion page</a>. Personal account, profile, lists, progress, reactions, private message content, and uploaded viewer media are removed or anonymized. Limited tombstoned records may be retained without your email, Firebase identity, avatar, biography, or public profile identifier so that abuse reports, moderation integrity, message-thread integrity, terms acceptance, and security history are not falsified.</p></section>
<section><h2>Your choices</h2><p>You can edit your profile, remove My List and progress items, delete messages where the product offers that control, block viewers, and request account deletion. Do not send passwords, verification links, or payment details through comments or messages.</p></section>`,
    );
  }

  @Get('terms')
  @Header('content-type', 'text/html; charset=utf-8')
  @Header('cache-control', 'public, max-age=3600')
  terms() {
    return page(
      'Terms of Use',
      `<section><h2>Your account</h2><p>Provide accurate registration information, keep your credentials secure, and use only your own account. You accept the current Terms when creating or completing an account. Access may be limited when an account is unverified, disabled, being deleted, or used to harm the service or other viewers.</p></section>
<section><h2>Catalogue and playback</h2><p>Titles are available only while publication, rights, territory, readiness, and availability rules permit. Availability can change. Do not copy, redistribute, bypass protection for, or commercially exploit TOBY TV streams or downloads.</p></section>
<section><h2>Community features</h2><p>Comments, messages, reactions, images, and reports must be lawful and respectful. Do not harass others, impersonate people, send malicious material, or publish content you do not have permission to share. TOBY TV may moderate, redact, or remove content and may restrict accounts to protect viewers and the service. You can report comments and block viewers.</p></section>
<section><h2>Account deletion</h2><p>You may delete an eligible ordinary viewer account through Account settings or the <a href="/api/v1/legal/account-deletion">public deletion page</a>. Administrator accounts require a safe role-transfer process so catalogue rights and audit records are not destroyed.</p></section>
<section><h2>Service operation</h2><p>TOBY TV works to provide a secure and reliable service, but network, device, rights, and provider conditions can interrupt availability. These Terms may be updated as the product and legal requirements change; a new version will be presented where renewed acceptance is required.</p></section>`,
    );
  }

  @Get('account-deletion')
  @Header('content-type', 'text/html; charset=utf-8')
  @Header('cache-control', 'no-store')
  accountDeletion() {
    const apiKey = JSON.stringify(this.config.firebase.webApiKey);
    return page(
      'Delete your TOBY TV account',
      `<section><h2>What happens</h2><p>After your identity is verified, TOBY TV disables the account, removes or anonymizes the account and viewing profile, My List, progress, reactions, review selections, notification state, private message content, and viewer-uploaded media, then deletes the Firebase Authentication account.</p><p>Limited non-identifying tombstones may remain only to preserve moderation reports, thread integrity, terms acceptance, security history, and administrator audit integrity. This action cannot be undone.</p></section>
<section><h2>Verify and delete</h2><p>Sign in with the same verified email and password used for TOBY TV. Your password is sent directly to Firebase Authentication and is not sent to or stored by the TOBY TV API.</p><label for="email">Email</label><input id="email" type="email" autocomplete="username" required><label for="password">Password</label><input id="password" type="password" autocomplete="current-password" required><label for="confirmation">Type DELETE</label><input id="confirmation" autocomplete="off" required><label class="check"><input id="understood" type="checkbox"><span>I understand that deletion is permanent.</span></label><button id="delete">Delete my account</button> <button class="secondary" id="reset">Send password reset</button><p id="status" class="status" role="status" aria-live="polite"></p></section>`,
      {
        script: `const key=${apiKey};const email=document.getElementById('email');const password=document.getElementById('password');const confirmation=document.getElementById('confirmation');const understood=document.getElementById('understood');const status=document.getElementById('status');const remove=document.getElementById('delete');const reset=document.getElementById('reset');function show(message,kind='danger'){status.textContent=message;status.className='status '+kind}async function firebase(path,body){const response=await fetch('https://identitytoolkit.googleapis.com/v1/accounts:'+path+'?key='+encodeURIComponent(key),{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body),referrerPolicy:'no-referrer'});const data=await response.json().catch(()=>({}));if(!response.ok)throw new Error('Firebase verification failed');return data}reset.addEventListener('click',async()=>{if(!email.value.trim()){show('Enter your account email first.');return}reset.disabled=true;try{await firebase('sendOobCode',{requestType:'PASSWORD_RESET',email:email.value.trim()});show('If the account exists, Firebase sent password-reset instructions.','success')}catch{show('Password reset could not be started. Try again.')}finally{reset.disabled=false}});remove.addEventListener('click',async()=>{if(confirmation.value.trim()!=='DELETE'||!understood.checked){show('Type DELETE and confirm that you understand.');return}remove.disabled=true;reset.disabled=true;show('Verifying and deleting your account…','');try{const auth=await firebase('signInWithPassword',{email:email.value.trim(),password:password.value,returnSecureToken:true});const response=await fetch('/api/v1/auth/account',{method:'DELETE',headers:{'content-type':'application/json','authorization':'Bearer '+auth.idToken},body:JSON.stringify({confirmation:'DELETE'}),credentials:'omit',referrerPolicy:'no-referrer'});const data=await response.json().catch(()=>({}));if(!response.ok)throw new Error(data?.error?.message||'Deletion could not be completed.');password.value='';show('Your TOBY TV account has been deleted.','success')}catch(error){show(error instanceof Error?error.message:'Deletion could not be completed. Try again.')}finally{remove.disabled=false;reset.disabled=false}});`,
      },
    );
  }
}
