<script lang="ts">
  import type { Snippet } from 'svelte';
  import CircleUserIcon from '@lucide/svelte/icons/circle-user';
  import KeyboardIcon from '@lucide/svelte/icons/keyboard';
  import LogInIcon from '@lucide/svelte/icons/log-in';
  import LogOutIcon from '@lucide/svelte/icons/log-out';
  import MenuIcon from '@lucide/svelte/icons/menu';
  import MoonIcon from '@lucide/svelte/icons/moon';
  import SettingsIcon from '@lucide/svelte/icons/settings';
  import ShieldCheckIcon from '@lucide/svelte/icons/shield-check';
  import SunIcon from '@lucide/svelte/icons/sun';
  import UserIcon from '@lucide/svelte/icons/user';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import CircleQuestionMarkIcon from '@lucide/svelte/icons/circle-question-mark';
  import { openTutorial, startTutorial, tutorial } from '../features/onboarding/bus.svelte';
  import { chapterForPath, viewerOf } from '../features/onboarding/catalog';
  import { manager, session } from '../lib/session/index.svelte';
  import AppShell from '../lib/ui/AppShell.svelte';
  import Banner from '../lib/ui/Banner.svelte';
  import Breadcrumbs from '../lib/ui/Breadcrumbs.svelte';
  import Button from '../lib/ui/Button.svelte';
  import IconButton from '../lib/ui/IconButton.svelte';
  import Menu, { type MenuItem } from '../lib/ui/Menu.svelte';
  import Sidebar from '../lib/ui/Sidebar.svelte';
  import TopBar from '../lib/ui/TopBar.svelte';
  import { bannerText, showBanner } from '../features/auth/cardLogic';
  import { config } from './config';
  import { layout } from './layout.svelte';
  import type { NavContext } from './nav';
  import { buildNav } from './nav';
  import ConflictDialog from '../lib/data/ConflictDialog.svelte';
  import ReauthDialog from './ReauthDialog.svelte';
  import PanelHost from './PanelHost.svelte';
  import { prefs, resolvedTheme, setSidebarCollapsed, sidebarCollapsed, toggleTheme } from './prefs.svelte';
  import { href, navigate } from './router.svelte';
  import { ROUTES } from './routes';
  import { SHELL } from './testids';
  import type { Crumb } from './types';

  let {
    ctx,
    crumbs,
    onpalette,
    onshortcuts,
    children,
  }: { ctx: NavContext; crumbs: Crumb[]; onpalette: () => void; onshortcuts: () => void; children: Snippet } = $props();

  let overlayOpen = $state(false);
  let cardBannerHidden = $state(false);
  const nav = $derived(buildNav(ROUTES, ctx));
  const collapsed = $derived(sidebarCollapsed(layout.phone, layout.compact, prefs.sidebar));
  const showSidebar = $derived(!layout.phone || overlayOpen);
  const me = $derived(session.me);
  const dark = $derived(prefs.theme && prefs.systemDark !== undefined && resolvedTheme() === 'dark');
  const pageChapter = $derived(chapterForPath(ctx.path, viewerOf(me, ctx.blocked)));

  $effect(() => {
    void ctx.path;
    void layout.phone;
    overlayOpen = false;
  });

  export function toggleSidebar() {
    if (layout.phone) overlayOpen = !overlayOpen;
    else setSidebarCollapsed(!collapsed);
  }

  const accountItems = $derived<MenuItem[]>([
    { id: 'profile', label: 'Mon compte', icon: UserIcon, onselect: () => navigate('/compte') },
    { id: 'security', label: 'Sécurité', icon: ShieldCheckIcon, onselect: () => navigate('/compte/securite') },
    { id: 'prefs', label: 'Préférences', icon: SettingsIcon, onselect: () => navigate('/compte/preferences') },
    { id: 'shortcuts', label: 'Raccourcis clavier', icon: KeyboardIcon, shortcut: '?', onselect: onshortcuts },
    { id: 'help', label: 'Aide et tutoriels', icon: CircleQuestionMarkIcon, shortcut: 'h', onselect: openTutorial },
    {
      id: 'logout',
      label: 'Se déconnecter',
      icon: LogOutIcon,
      separatorBefore: true,
      testid: SHELL.logout,
      onselect: async () => {
        await manager.logout();
        navigate('/connexion', { replace: true });
      },
    },
  ]);

  const roleLabel = $derived(me ? { observer: 'Observateur', coordinator: 'Coordinateur', admin: 'Administrateur' }[me.role] : '');
</script>

{#snippet sidebar()}
  {#if showSidebar}
    {#if overlayOpen}<div class="scrim" role="presentation" onclick={() => (overlayOpen = false)}></div>{/if}
    <Sidebar
      groups={nav.groups}
      footerItems={nav.footer}
      collapsed={collapsed && !overlayOpen}
      overlay={overlayOpen}
      brandHref={href(session.me ? '/carte' : '/')}
      logoSrc={config.publicUrl('logo.svg')}
      ontoggle={toggleSidebar}
    >
      {#snippet footer({ collapsed: rail })}
        {#if me && tutorial.dock}<tutorial.dock {rail} />{/if}
        <div class={['tools', { rail }]}>
          <IconButton icon={KeyboardIcon} label="Raccourcis clavier" shortcut="?" size="sm" onclick={onshortcuts} testid={SHELL.sidebarShortcuts} tooltip={rail ? 'right' : 'top'} />
          {#if me}<IconButton icon={CircleQuestionMarkIcon} label="Aide et tutoriels" shortcut="h" size="sm" onclick={openTutorial} testid={SHELL.sidebarHelp} tooltip={rail ? 'right' : 'top'} />{/if}
          <IconButton
            icon={dark ? SunIcon : MoonIcon}
            label={dark ? 'Thème clair' : 'Thème sombre'}
            size="sm"
            onclick={toggleTheme}
            testid={SHELL.sidebarTheme}
            tooltip={rail ? 'right' : 'top'}
          />
          {#if !me && !rail}
            <Button variant="primary" size="sm" icon={LogInIcon} href={href(`/connexion?suite=${encodeURIComponent(ctx.path)}`)} testid={SHELL.sidebarLogin} full>Se connecter</Button>
          {:else if !me}
            <IconButton icon={LogInIcon} label="Se connecter" size="sm" onclick={() => navigate('/connexion')} testid={SHELL.sidebarLogin} tooltip="right" />
          {/if}
        </div>
      {/snippet}
    </Sidebar>
  {/if}
{/snippet}

{#snippet crumbBar()}
  {#if crumbs.length}<Breadcrumbs {crumbs} hrefFor={href} testid={SHELL.breadcrumbs} />{/if}
{/snippet}

{#snippet topbar()}
  <TopBar onsearch={onpalette} crumbs={crumbBar}>
    {#snippet leading()}
      {#if layout.phone}<IconButton icon={MenuIcon} label="Menu" onclick={toggleSidebar} />{/if}
    {/snippet}
    {#snippet trailing()}
      {#if pageChapter}
        <IconButton icon={CircleQuestionMarkIcon} label="Tutoriel : {pageChapter.title}" onclick={() => startTutorial(pageChapter.id)} testid={SHELL.pageTour} tooltip="bottom" />
      {/if}
      {#if me}
        <Menu items={accountItems} label="Menu du compte" align="end">
          {#snippet header()}
            <div class="who">
              <strong>{me.display_name ?? me.pseudonym}</strong>
              <span class="muted">@{me.pseudonym} · {roleLabel}</span>
            </div>
          {/snippet}
          {#snippet trigger({ props })}
            <button type="button" class="account" data-testid={SHELL.account} {...props}>
              <CircleUserIcon size={18} strokeWidth={1.75} aria-hidden="true" />
              <span class="pseudo">{me.pseudonym}</span>
              <ChevronDownIcon size={14} strokeWidth={1.75} aria-hidden="true" />
            </button>
          {/snippet}
        </Menu>
      {/if}
    {/snippet}
  </TopBar>
{/snippet}

{#snippet banners()}
  {#if layout.phone}
    <Banner tone="info" testid={SHELL.bannerMobileApps}>Pour le terrain, utilisez l’application mobile.</Banner>
  {/if}
  {#if me && showBanner(me, cardBannerHidden)}
    <Banner tone="warning" testid={SHELL.bannerMembershipCard}>
      {bannerText(me.membership_card)}
      {#snippet action()}
        <Button size="sm" variant="primary" onclick={() => navigate('/compte#carte')} testid={SHELL.bannerMembershipCardSend}>Envoyer</Button>
        <Button size="sm" onclick={() => (cardBannerHidden = true)} testid={SHELL.bannerMembershipCardLater}>Plus tard</Button>
      {/snippet}
    </Banner>
  {/if}
  {#if !layout.online}
    <Banner tone="offline" testid={SHELL.bannerOffline}>Hors ligne : les modifications sont désactivées.</Banner>
  {/if}
{/snippet}

{#snippet panelSnippet()}
  <PanelHost modal={layout.compact || layout.phone} />
{/snippet}

<ConflictDialog />
<ReauthDialog />

<AppShell sidebar={layout.phone && !overlayOpen ? undefined : sidebar} {topbar} {banners} panel={panelSnippet}>
  {@render children()}
</AppShell>

<style>
  .scrim {
    position: fixed;
    inset: 0;
    z-index: 44;
    background: var(--scrim);
  }
  .tools {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    padding: 0 var(--space-2);
  }
  .tools.rail {
    flex-direction: column;
  }
  .account {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    font-weight: 500;
  }
  .account:hover {
    background: var(--hover);
  }
  .account :global(svg) {
    color: var(--text-muted);
  }
  .who {
    display: grid;
    gap: 2px;
    font: var(--text-sm);
  }
  @media (max-width: 767px) {
    .pseudo {
      display: none;
    }
  }
</style>
