<script setup lang="ts">
/**
 * Menu, the last tab of the phone's bottom bar: every place that has no tab of its own.
 * Customers moved from the bar to a button on the Daybook (owner, 2026-12-14); computers keep the side menu.
 */
import { onMounted } from 'vue'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import SettingsRow from '@/components/ui/SettingsRow.vue'
import { usePlusTools } from '@/features/tools/plusTools'

const { t } = useI18n()
const plusTools = usePlusTools()
onMounted(() => void plusTools.ensure())
</script>

<template>
  <PageHeader :title="t('nav.menu')" />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <nav class="rounded-2xl border border-slate-200 bg-white divide-y divide-slate-200 overflow-hidden" :aria-label="t('nav.menu')" data-testid="menu-main">
      <SettingsRow icon="games" :title="t('nav.games')" :hint="t('games.menuHint')" :to="{ name: 'games' }" data-testid="menu-games" />
      <SettingsRow icon="report" :title="t('nav.reports')" :hint="t('nav.reportsHint')" :to="{ name: 'reports' }" />
      <SettingsRow icon="payment" :title="t('nav.accounts')" :hint="t('settings.accountsHint')" :to="{ name: 'accounts' }" />
      <SettingsRow icon="cash" :title="t('tools.day.countTitle')" :hint="t('add.countHint')" :to="{ name: 'count-money' }" data-testid="menu-count" />
      <SettingsRow icon="stock" :title="t('suppliers.title')" :hint="t('suppliers.hint')" :to="{ name: 'suppliers' }" data-testid="menu-suppliers" />
      <SettingsRow icon="transfer" :title="t('loans.title')" :hint="t('nav.loansHint')" :to="{ name: 'loans' }" />
      <SettingsRow
        v-for="tool in plusTools.tools.value"
        :key="tool.feature"
        icon="flag"
        :title="t(`tools.names.${tool.feature}`)"
        :hint="t(`tools.about.${tool.feature}`)"
        :to="{ name: tool.route }"
        :data-testid="`menu-tool-${tool.feature}`"
      />
    </nav>
    <nav class="rounded-2xl border border-slate-200 bg-white divide-y divide-slate-200 overflow-hidden" :aria-label="t('nav.settings')" data-testid="menu-more">
      <SettingsRow icon="settings" :title="t('nav.settings')" :to="{ name: 'settings' }" />
      <SettingsRow icon="owner" :title="t('nav.profile')" :to="{ name: 'profile' }" />
      <SettingsRow icon="book" :title="t('help.title')" :to="{ name: 'help' }" />
      <SettingsRow icon="paper" :title="t('about.title')" :to="{ name: 'about' }" />
    </nav>
  </section>
</template>
