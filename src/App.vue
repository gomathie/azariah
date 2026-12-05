<script setup lang="ts">
import { RouterView } from 'vue-router'
import SyncReminder from '@/components/SyncReminder.vue'
import UpdateBanner from '@/components/UpdateBanner.vue'
</script>

<template>
  <SyncReminder />
  <UpdateBanner />
  <RouterView />
</template>
