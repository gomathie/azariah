<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import { LOCALE_NAMES, persistLocale, SUPPORTED_LOCALES, type Locale } from '@/i18n'
import { useAuthStore } from '@/stores/auth'

const { t, locale } = useI18n()
const auth = useAuthStore()

function setLocale(next: string) {
  const loc = next as Locale
  locale.value = loc
  persistLocale(loc)
}

const content = computed(() => {
  const loc = (locale.value as Locale) || 'en'
  const dict = {
    en: {
      eyebrow: 'Offline-Ready Daily Bookkeeping',
      title1: 'Every sale counted.',
      title2: 'Every cedi accounted for.',
      subtitle:
        'Built for market kiosks, provisions shops, food joints, and trade stalls. Track daily cash and Mobile Money, collect customer debts on time, and get instant financial statements — with zero accounting complexity and full offline resilience.',
      ctaPrimary: 'Create Your Shop — Free',
      openShop: 'Open Your Shop Dashboard',
      trustedBy: 'Trusted by real shopkeepers & traders',
      trustedSub: 'Across Makola, Kejetia, Madina, and regional markets',
      autoSync: 'Auto-Sync Active',
      offlineReady: 'Offline-Ready',
      storiesTitle: 'Real People, Real Shops',
      storiesSubtitle: 'Built for traders who cannot afford to lose a single cedi.',
      storiesDesc: 'Here is how business owners run their stalls, stores, and service studios using Azaria every single day.',
      fiveQuestionsEyebrow: 'Simple Before Sophisticated',
      fiveQuestionsTitle: 'The essential questions you need to answer every night.',
      fiveQuestionsDesc: 'No chart of accounts. No debit-credit confusion. Just the critical financial truth about your enterprise.',
      resilienceTitle: 'Full Offline Functionality',
      resilienceDesc: 'Bad weather or local power cuts will never lock your registers. Every sale is written to your local device database, syncing the second connectivity returns.',
      resiliencePill: 'IndexedDB storage · Zero data loss',
      storyBadge: 'The Story Behind the Name',
      storyTitle: 'Why the name Azaria?',
      storyP1: 'The name comes from Azariah, who was thrown into a blazing furnace in the book of Daniel and walked out unharmed — without even the smell of smoke on his clothes. The name means "the Lord has helped".',
      storyP2: 'Running a small business can feel like that furnace: unpredictable prices, delayed payments, and high pressure. Clear, daily records ensure that what you spent years building comes through the fire still standing.',
      storyLink: 'Read the full story of Azaria',
      finalTitle: "Take control of your shop's numbers tonight.",
      finalSubtitle: 'No accounting training. No expensive equipment. Just the phone in your hand and the clarity your business deserves.',
      sampleSaleLabel: "Today's Sales",
      sampleTxns: '8 transactions recorded',
      sampleMoneyLabel: 'Money Available',
      sampleMoneySub: 'Cash + MTN MoMo + Bank',
      sampleDebtLabel: 'Customer Debts',
      sampleDebtSub: '3 customers owe you',
    },
    fr: {
      eyebrow: 'Comptabilité quotidienne hors ligne',
      title1: 'Chaque vente comptée.',
      title2: 'Chaque franc sous contrôle.',
      subtitle:
        'Conçu pour les boutiques, marchands, maquis et ateliers artisanaux. Suivez les espèces et le Mobile Money, recouvrez les dettes clients et obtenez des bilans instantanés — sans jargon comptable et 100% hors ligne.',
      ctaPrimary: 'Créer votre boutique — Gratuit',
      openShop: 'Ouvrir votre tableau de bord',
      trustedBy: 'Adopté par les commerçants et artisans',
      trustedSub: 'Sur les marchés d’Accra, Kumasi et de la sous-région',
      autoSync: 'Synchronisation active',
      offlineReady: 'Prêt hors ligne',
      storiesTitle: 'Commerçants réels, boutiques réelles',
      storiesSubtitle: 'Conçu pour ceux qui ne peuvent pas se permettre de perdre de l’argent.',
      storiesDesc: 'Découvrez comment les gérants de boutique utilisent Azaria chaque jour pour faire prospérer leur commerce.',
      fiveQuestionsEyebrow: 'Simple avant d’être sophistiqué',
      fiveQuestionsTitle: 'Les questions essentielles à vous poser chaque soir.',
      fiveQuestionsDesc: 'Pas de plan comptable. Pas de débit-crédit compliqué. Uniquement la réalité claire de vos finances.',
      resilienceTitle: 'Fonctionne à 100% hors ligne',
      resilienceDesc: 'Coupures de réseau ou orages sur le marché : rien ne bloque votre caisse. Chaque vente est enregistrée sur votre téléphone et synchronisée dès le retour du signal.',
      resiliencePill: 'Stockage IndexedDB · Zéro perte de données',
      storyBadge: 'L’Histoire du Nom',
      storyTitle: 'Pourquoi le nom Azaria ?',
      storyP1: 'Le nom provient d’Azaria, qui fut jeté dans la fournaise ardente dans le livre de Daniel et en sortit indemne — sans même l’odeur de la fumée sur ses vêtements. Ce nom signifie « le Seigneur a secouru ».',
      storyP2: 'Gérer une entreprise ressemble souvent à cette fournaise : hausse des prix, retards de paiement, pressions. Des comptes précis et quotidiens vous aident à traverser le feu en gardant vos acquis intacts.',
      storyLink: 'Lire toute l’histoire d’Azaria',
      finalTitle: 'Prenez le contrôle des chiffres de votre boutique ce soir.',
      finalSubtitle: 'Aucune formation comptable nécessaire. Pas de matériel coûteux. Juste votre téléphone et la sérénité que vous méritez.',
      sampleSaleLabel: "Ventes d'aujourd'hui",
      sampleTxns: '8 ventes enregistrées',
      sampleMoneyLabel: 'Argent disponible',
      sampleMoneySub: 'Caisse + MoMo + Banque',
      sampleDebtLabel: 'Dettes clients',
      sampleDebtSub: '3 clients vous doivent',
    },
    tw: {
      eyebrow: 'Nwoma a ɛyɛ adwuma bere a intanɛt nni hɔ',
      title1: 'Adetɔn biara a wɔakan.',
      title2: 'Sidi biara a ɛwɔ ne kwan so.',
      subtitle:
        'Wɔayɛ ama adwumayɛfo, aguadifo, nnuan tɔnfo ne nsaanodwumayɛfo. Hu sika a ɛwɔ wo nsam ne Mobile Money, gye wo ka wɔ berɛ a ɛsɛ mu, na hu wo mfaso berɛ biara — intanɛt nni hɔ mpo a ɛyɛ adwuma.',
      ctaPrimary: 'Bue Wo Sotɔɔ — Kwa',
      openShop: 'Bue Wo Sotɔɔ Dashboard',
      trustedBy: 'Aguadifo titsire a wɔwɔ Ghana na wɔde yɛ adwuma',
      trustedSub: 'Wɔ Makola, Kejetia, Madina ne gua akɛse nyinaa so',
      autoSync: 'Ɛsoma kɔ no ara pɛ',
      offlineReady: 'Yɛ adwuma bere a intanɛt nni hɔ',
      storiesTitle: 'Nnipa Ankasa, Nnwuma Ankasa',
      storiesSubtitle: 'Wɔayɛ ama aguadifo a wɔmpɛ sɛ sidi baako mpo yera.',
      storiesDesc: 'Sɛnea sotɔɔ wura ne gua so adwumayɛfo de Azaria di dwuma da biara.',
      fiveQuestionsEyebrow: 'Mmerɛw Ansa na Akɔ Akyiri',
      fiveQuestionsTitle: 'Nsɛmmisa a ɛsɛ sɛ wubua anadwo biara.',
      fiveQuestionsDesc: 'Accounting nkyerɛwde a ɛyɛ den nni mu. Nokware a ɛfa wo sika ho pɛpɛɛpɛ.',
      resilienceTitle: 'Ɛyɛ Adwuma Bere a Intanɛt Nni Hɔ Koraa',
      resilienceDesc: 'Nsu tɔ anaa intanɛt kɔ mpo a, wo sotɔɔ ntumi nsi. Ɛkora biribiara so wɔ wo fon mu, na sɛ intanɛt san ba a, ɛsoma ne nyinaa kɔ n’ankasa.',
      resiliencePill: 'IndexedDB akorae · Sika kyerɛw biara nyera',
      storyBadge: 'Nea Edin No Kyerɛ',
      storyTitle: 'Adɛn nti na wɔfrɛ no Azaria?',
      storyP1: 'Edin no fi Azaria (Abednego) a wɔtow no guu ogya fononoo no mu wɔ Daniel nhoma no mu nanso biribiara anyɛ no — ogya wusiw mpo anka ne ntama. Edin no kyerɛ sɛ "Awurade aboa".',
      storyP2: 'Adwuma a obi yɛ betumi ayɛ sɛ ogya fononoo saa: nneɛma bo yɛ den, adetɔfo ntua ka ntem, na adwinnwen dɔɔso. Nkyerɛwee a emu da hɔ na ɛma wo de wo nsa si nea woayɛ no so brɛbrɛ.',
      storyLink: 'Kenkan Azaria abakɔsɛm no nyinaa',
      finalTitle: 'Fa wo sotɔɔ sika nhyehyɛe to wo nsam anadwo yi.',
      finalSubtitle: 'Ɛnhia sɛ wokɔ sukuu kɔsua sika kora. Mfididua a ne bo yɛ den biara nni ho. Wo fon kɛkɛ na fa hu wo sika akwantu.',
      sampleSaleLabel: 'Adetɔn Ɛnnɛ',
      sampleTxns: 'Adetɔn 8 a wɔakyerɛw',
      sampleMoneyLabel: 'Sika a Ɛwɔ Hɔ',
      sampleMoneySub: 'Nsam sika + MoMo + Sikakorabea',
      sampleDebtLabel: 'Adetɔfo Ka',
      sampleDebtSub: 'Adetɔfo 3 de wo ka',
    },
  }
  return dict[loc] || dict.en
})

const merchants = computed(() => {
  const loc = (locale.value as Locale) || 'en'
  if (loc === 'fr') {
    return [
      {
        name: 'Ama Serwaa',
        business: 'Serwaa Vivres & Provisions',
        location: 'Grand Marché de Makola, Accra',
        image: '/merchants/ama.jpg?v=2',
        quote: 'Avant Azaria, les clients prenaient des marchandises à crédit sur des bouts de papier qui se perdaient. Maintenant, j’enregistre chaque dette sur mon téléphone. En un mois, j’ai recouvré plus de 1 400 GHS oubliés.',
        tag: 'Détail & Demi-gros',
      },
      {
        name: 'Kofi Mensah',
        business: 'Mensah Quincaillerie & Électricité',
        location: 'Marché de Kejetia, Kumasi',
        image: '/merchants/kofi.jpg?v=2',
        quote: 'Quand la pluie coupe le réseau sur le marché, les autres logiciels plantent. Azaria continue sans hésiter. Il enregistre chaque vente sur le téléphone et synchronise tout discrètement dès que le réseau revient.',
        tag: 'Quincaillerie & Équipement',
      },
      {
        name: 'Grace Ofori',
        business: 'Style & Grace Salon de Coiffure',
        location: 'Osu, Accra',
        image: '/merchants/grace.jpg?v=2',
        quote: 'J’encaisse en espèces et par Mobile Money toute la journée. Le soir, je perdais un temps fou à compter. Azaria sépare la caisse physique du portefeuille MoMo automatiquement et sans la moindre erreur.',
        tag: 'Salon & Beauté',
      },
    ]
  }
  if (loc === 'tw') {
    return [
      {
        name: 'Ama Serwaa',
        business: 'Serwaa Coldstore & Provisions',
        location: 'Makola Gua So, Nkran',
        image: '/merchants/ama.jpg?v=2',
        quote: 'Kane no, nkurɔfo bɛfa nneɛma bɔseɛ na meakyerɛw wɔ nwoma kumaa bi mu a ɛtew anaa nsu fɔw. Seesei de, mereka kyerɛw wɔ me fon so ntɛm ara. Bosome baako pɛ mu no, migyee me sika boro 1,400 GHS a na me werɛ afi.',
        tag: 'Adetɔn & Nneɛma dodoɔ',
      },
      {
        name: 'Kofi Mensah',
        business: 'Mensah Hardware & Anyinam Agyapadeɛ',
        location: 'Kejetia Gua So, Kumasi',
        image: '/merchants/kofi.jpg?v=2',
        quote: 'Sɛ nsu tɔ wɔ gua no so na intanɛt kɔ koraa a, app afoforo no gyae adwuma. Azaria de, ɛnsi da. Ɛkora adetɔn biara so wɔ me fon mu, na intanɛt san ba a, ɛsoma ne nyinaa kɔ.',
        tag: 'Nfididua & Dadeɛ',
      },
      {
        name: 'Grace Ofori',
        business: 'Style & Grace Tiri Nwi Yie',
        location: 'Osu, Nkran',
        image: '/merchants/grace.jpg?v=2',
        quote: 'Migye sika pa ne MTN MoMo da biara. Anwummere bere no, na mebrɛ ansa na matumi akan me sika. Azaria mu no, ɛkyekyɛ sika a ɛwɔ m’adaka mu ne me MoMo wallet pɛpɛɛpɛ a mfomso biara nni mu.',
        tag: 'Ahosiesie & Tiri Nwi',
      },
    ]
  }
  return [
    {
      name: 'Ama Serwaa',
      business: 'Serwaa Coldstore & Provisions',
      location: 'Makola Market, Accra',
      image: '/merchants/ama.jpg?v=2',
      quote: 'Before Azaria, people took goods on credit and it lived in an exercise book that got wet or lost. Now I record customer debt right on my phone. In one month I recovered over 1,400 GHS I would have forgotten.',
      tag: 'Retail & Wholesale',
    },
    {
      name: 'Kofi Mensah',
      business: 'Mensah Electricals & Hardware',
      location: 'Kejetia Market, Kumasi',
      image: '/merchants/kofi.jpg?v=2',
      quote: 'When rain hits the market and network towers go dark, standard accounting apps freeze. Azaria does not stop. It saves every sale to my phone and syncs silently when the connection returns.',
      tag: 'Hardware & Spares',
    },
    {
      name: 'Grace Ofori',
      business: 'Style & Grace Beauty Studio',
      location: 'Osu, Accra',
      image: '/merchants/grace.jpg?v=2',
      quote: 'I take cash and MTN Mobile Money all day. At 8 PM I used to spend an hour trying to balance both. Azaria separates cash drawer money from MoMo wallet automatically with zero math errors.',
      tag: 'Salon & Services',
    },
  ]
})

const questions = computed(() => {
  const loc = (locale.value as Locale) || 'en'
  if (loc === 'fr') {
    return [
      {
        number: '01',
        question: "Combien ai-je vendu aujourd'hui ?",
        description: 'Enregistrez toute vente en moins de 5 secondes avec répartition espèces, MoMo ou crédit.',
        icon: 'sale' as const,
      },
      {
        number: '02',
        question: "Combien d'argent liquide et de mobile money ai-je ?",
        description: 'Solde multi-comptes en direct : caisse physique, MTN MoMo et banque séparés clairement.',
        icon: 'payment' as const,
      },
      {
        number: '03',
        question: 'Qui doit de l’argent à mon entreprise ?',
        description: 'Un registre des dettes clients qui retient chaque crédit et enregistre les remboursements en un clic.',
        icon: 'people' as const,
      },
      {
        number: '04',
        question: 'Où va réellement mon argent ?',
        description: 'Catégorisez loyer, transport, électricité et réassorts sans aucun jargon comptable confus.',
        icon: 'expense' as const,
      },
      {
        number: '05',
        question: 'Mon entreprise progresse-t-elle ?',
        description: 'Bilans journaliers automatiques et exports 1 clic en PDF et Excel pour vos banques et partenaires.',
        icon: 'report' as const,
      },
      {
        number: '06',
        question: "L'application fonctionne-t-elle sans connexion ?",
        description: 'Coupures de courant ou pannes de réseau ne bloquent jamais votre caisse. Tout s’enregistre sur votre téléphone et synchronise au retour.',
        icon: 'shield' as const,
      },
    ]
  }
  if (loc === 'tw') {
    return [
      {
        number: '01',
        question: 'Nneɛma a metɔnee nnɛ no, ne bo yɛ ahe?',
        description: 'Kyerɛw adetɔn biara wɔ simma kakraa bi mu — nsam sika, MoMo anaa bɔseɛ.',
        icon: 'sale' as const,
      },
      {
        number: '02',
        question: 'Sika a ɛwɔ me nsam ne me MoMo so yɛ ahe pɔtee?',
        description: 'Hu sika a ɛwɔ wo nsam, wo MTN MoMo so, ne sikakorabea mu pefee da biara.',
        icon: 'payment' as const,
      },
      {
        number: '03',
        question: 'Hwan na ɔde me sotɔɔ ka, na ne bo yɛ ahe?',
        description: 'Kyerɛw bɔseɛ biara a obi afa na gye wo sika wɔ berɛ a ɛsɛ mu a werɛ remfi.',
        icon: 'people' as const,
      },
      {
        number: '04',
        question: 'Ɛhe na me sika no nyinaa kɔ ankasa?',
        description: 'Hu sika a wokɔtɔɔ nneɛma foforo, dan ka, ne anyinam ahoɔden a ɛrenyɛ basabasa.',
        icon: 'expense' as const,
      },
      {
        number: '05',
        question: 'Me sotɔɔ yi renyin ampa anaa?',
        description: 'Da biara amanneɛbɔ a ɛba n’ankasa, ne PDF ne Excel nkyerɛwee a wutumi gye de kyerɛ afoforo.',
        icon: 'report' as const,
      },
      {
        number: '06',
        question: 'Intanɛte kɔ mpo a, ɛbɛyɛ adwuma yie anaa?',
        description: 'Anyinam ahoɔden kɔ anaa nkitahodi te mpo a, wutumi tɔn wo nneɛma ma ɛkyerɛw wo fon so, na ɛba a ɛde kɔ ankasa.',
        icon: 'shield' as const,
      },
    ]
  }
  return [
    {
      number: '01',
      question: 'How much did I sell today?',
      description: 'Log any sale in under 5 seconds with item tags, cash vs. MoMo breakdown, or credit.',
      icon: 'sale' as const,
    },
    {
      number: '02',
      question: 'How much cash and mobile money do I actually have?',
      description: 'Live multi-account balance showing physical cash drawer, MTN MoMo, and bank totals separately.',
      icon: 'payment' as const,
    },
    {
      number: '03',
      question: 'Who owes my business, and how much?',
      description: 'A customer debt ledger that remembers every credit sale and logs partial repayments in one tap.',
      icon: 'people' as const,
    },
    {
      number: '04',
      question: 'Where is my money going?',
      description: 'Categorize shop rent, transport, electricity, and stock restocking without confusing accounting jargon.',
      icon: 'expense' as const,
    },
    {
      number: '05',
      question: 'Is my shop actually growing?',
      description: 'Automated daily summaries, sales trends, and 1-click audit-ready PDF and Excel statement exports.',
      icon: 'report' as const,
    },
    {
      number: '06',
      question: 'Will it work without reliable internet?',
      description: 'Bad weather or local power cuts will never stop your sales. Records write directly to your phone and sync silently when connectivity returns.',
      icon: 'shield' as const,
    },
  ]
})
</script>

<template>
  <div class="min-h-screen bg-slate-50 text-slate-900 flex flex-col font-sans selection:bg-brand-100 selection:text-brand-900">
    <!-- Navigation Bar -->
    <header class="sticky top-0 z-30 bg-white/95 backdrop-blur-md border-b border-slate-200">
      <div class="max-w-6xl mx-auto px-4 sm:px-6 h-16 flex items-center justify-between gap-4">
        <RouterLink :to="{ name: 'welcome' }" class="flex items-center gap-2.5 sm:gap-3 group shrink-0">
          <BrandMark class="size-8 sm:size-9 shrink-0 transition-transform group-hover:scale-105" />
          <div class="flex flex-col">
            <span class="text-lg sm:text-xl font-extrabold text-brand-900 tracking-tight leading-none">{{ t('app.name') }}</span>
            <span class="hidden sm:inline-block text-[10px] text-slate-500 font-medium tracking-wider uppercase mt-0.5">{{ t('app.tagline') }}</span>
          </div>
        </RouterLink>

        <!-- Right navigation items -->
        <div class="flex items-center gap-2 sm:gap-3 shrink-0">
          <!-- Language selector -->
          <div class="relative">
            <select
              class="appearance-none rounded-lg border border-slate-200 bg-slate-50 hover:bg-slate-100 text-xs font-medium text-slate-700 py-1.5 pl-2.5 pr-6 cursor-pointer focus:outline-none focus:ring-2 focus:ring-brand-600"
              :value="locale"
              @change="setLocale(($event.target as HTMLSelectElement).value)"
            >
              <option v-for="l in SUPPORTED_LOCALES" :key="l" :value="l">{{ LOCALE_NAMES[l] }}</option>
            </select>
            <span class="pointer-events-none absolute right-2 top-1/2 -translate-y-1/2 text-slate-400 text-[10px]" aria-hidden="true">▼</span>
          </div>

          <template v-if="auth.isSignedIn">
            <RouterLink
              :to="{ name: 'home' }"
              class="inline-flex items-center justify-center gap-1.5 rounded-lg sm:rounded-xl bg-brand-700 hover:bg-brand-800 text-white px-2.5 sm:px-4 py-1.5 sm:py-2 text-xs sm:text-sm font-semibold shadow-sm hover:shadow transition-all whitespace-nowrap shrink-0"
            >
              <span class="sm:hidden">App &rarr;</span>
              <span class="hidden sm:inline">{{ content.openShop }} &rarr;</span>
            </RouterLink>
          </template>
          <template v-else>
            <RouterLink
              :to="{ name: 'login' }"
              class="hidden sm:inline-flex items-center justify-center rounded-xl px-4 py-2 text-sm font-semibold text-slate-700 hover:text-brand-800 hover:bg-slate-100 transition-colors whitespace-nowrap"
            >
              {{ t('auth.signIn') }}
            </RouterLink>
            <RouterLink
              :to="{ name: 'signup' }"
              class="inline-flex items-center justify-center rounded-lg sm:rounded-xl bg-brand-700 hover:bg-brand-800 text-white px-2.5 sm:px-4 py-1.5 sm:py-2 text-xs sm:text-sm font-semibold shadow-sm hover:shadow transition-all whitespace-nowrap shrink-0"
            >
              <span class="sm:hidden">Sign up</span>
              <span class="hidden sm:inline">{{ t('auth.signUp') }}</span>
            </RouterLink>
          </template>
        </div>
      </div>
    </header>

    <main class="flex-1">
      <!-- Hero Section with Device Preview -->
      <section class="relative overflow-hidden pt-12 pb-16 sm:pt-16 sm:pb-24 border-b border-slate-200 bg-gradient-to-b from-brand-50/70 via-slate-50 to-white">
        <div class="max-w-6xl mx-auto px-4 sm:px-6">
          <div class="grid grid-cols-1 lg:grid-cols-12 gap-12 items-center">
            <!-- Left Column: Copy & Actions -->
            <div class="lg:col-span-7 space-y-6 text-left">
              <div class="flex items-center gap-2.5">
                <span class="h-0.5 w-6 bg-brand-700 rounded-full"></span>
                <h2 class="text-xs font-bold uppercase tracking-widest text-brand-800">
                  Welcome to Azaria
                </h2>
              </div>

              <h1 class="text-4xl sm:text-5xl lg:text-6xl font-extrabold text-slate-950 tracking-tight leading-[1.12]">
                {{ content.title1 }}
                <span class="block text-brand-700 mt-1">{{ content.title2 }}</span>
              </h1>

              <p class="text-base sm:text-lg text-slate-600 leading-relaxed max-w-xl font-normal">
                {{ content.subtitle }}
              </p>

              <!-- CTAs -->
              <div class="flex flex-col sm:flex-row items-stretch sm:items-center gap-3 pt-2">
                <RouterLink
                  v-if="auth.isSignedIn"
                  :to="{ name: 'home' }"
                  class="inline-flex items-center justify-center gap-2 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-bold text-base px-8 py-3.5 shadow-md hover:shadow-lg transition-all"
                >
                  <span>{{ content.openShop }}</span>
                  <span aria-hidden="true">&rarr;</span>
                </RouterLink>
                <template v-else>
                  <RouterLink
                    :to="{ name: 'signup' }"
                    class="inline-flex items-center justify-center gap-2 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-bold text-base px-8 py-3.5 shadow-md hover:shadow-lg transition-all text-center"
                  >
                    <span>{{ content.ctaPrimary }}</span>
                    <span aria-hidden="true">&rarr;</span>
                  </RouterLink>
                  <RouterLink
                    :to="{ name: 'login' }"
                    class="inline-flex items-center justify-center rounded-xl bg-white border border-slate-300 hover:border-slate-400 text-slate-800 font-semibold text-base px-6 py-3.5 shadow-sm hover:bg-slate-50 transition-all text-center"
                  >
                    {{ t('auth.signIn') }}
                  </RouterLink>
                </template>
              </div>

              <!-- Social Proof with Real Merchant Avatars -->
              <div class="pt-6 border-t border-slate-200/80 flex items-center gap-4">
                <div class="flex -space-x-2.5 overflow-hidden">
                  <img
                    v-for="(m, i) in merchants"
                    :key="i"
                    :src="m.image"
                    :alt="m.name"
                    class="inline-block size-10 rounded-full ring-2 ring-white object-cover shadow-sm"
                  />
                </div>
                <div class="text-xs text-slate-600">
                  <p class="font-bold text-slate-900">{{ content.trustedBy }}</p>
                  <p class="text-slate-500">{{ content.trustedSub }}</p>
                </div>
              </div>
            </div>

            <!-- Right Column: Phone Mockup with Actual Azaria Screenshot -->
            <div class="lg:col-span-5 flex justify-center">
              <div class="relative w-full max-w-[320px]">
                <!-- Phone Bezel Frame -->
                <div class="relative rounded-[40px] border-[6px] border-slate-800 bg-slate-900 p-2 shadow-2xl">
                  <!-- Phone speaker notch -->
                  <div class="absolute top-4 left-1/2 -translate-x-1/2 w-20 h-4 bg-slate-800 rounded-full z-20"></div>

                  <!-- Phone Screen Content -->
                  <div class="relative overflow-hidden rounded-[32px] bg-slate-50 border border-slate-700 aspect-[9/18]">
                    <img
                      src="/shots/en-home.png"
                      alt="Azaria live app interface on smartphone"
                      class="w-full h-full object-cover object-top"
                    />

                    <!-- Overlay live status pill -->
                    <div class="absolute bottom-3 left-3 right-3 bg-white/95 backdrop-blur-sm border border-slate-200 rounded-xl p-2.5 shadow-lg flex items-center justify-between text-left">
                      <div class="flex items-center gap-2">
                        <span class="size-2.5 rounded-full bg-emerald-500"></span>
                        <span class="text-xs font-semibold text-slate-800">{{ content.autoSync }}</span>
                      </div>
                      <span class="text-[11px] font-medium text-brand-800 bg-brand-50 px-2 py-0.5 rounded-md">{{ content.offlineReady }}</span>
                    </div>
                  </div>
                </div>

                <!-- Decorative backdrop glow -->
                <div class="absolute -inset-4 bg-gradient-to-tr from-brand-600/20 to-amber-500/10 blur-2xl -z-10 rounded-full"></div>
              </div>
            </div>
          </div>
        </div>
      </section>

      <!-- Real African Merchants & Stories Section -->
      <section class="py-16 sm:py-24 bg-white border-b border-slate-200">
        <div class="max-w-6xl mx-auto px-4 sm:px-6 space-y-12">
          <div class="text-center max-w-2xl mx-auto space-y-3">
            <span class="text-xs font-bold uppercase tracking-wider text-brand-700">{{ content.storiesTitle }}</span>
            <h2 class="text-2xl sm:text-4xl font-extrabold text-slate-900 tracking-tight">{{ content.storiesSubtitle }}</h2>
            <p class="text-slate-600 text-sm sm:text-base">
              {{ content.storiesDesc }}
            </p>
          </div>

          <div class="grid grid-cols-1 md:grid-cols-3 gap-8">
            <div
              v-for="(m, i) in merchants"
              :key="i"
              class="rounded-2xl border border-slate-200 bg-slate-50/60 p-6 flex flex-col justify-between space-y-6 hover:shadow-md hover:border-brand-200 transition-all"
            >
              <div class="space-y-4">
                <span class="inline-block text-[11px] font-semibold tracking-wide uppercase px-2.5 py-1 rounded-md bg-brand-100 text-brand-900">
                  {{ m.tag }}
                </span>
                <p class="text-sm text-slate-700 leading-relaxed italic">
                  &ldquo;{{ m.quote }}&rdquo;
                </p>
              </div>

              <div class="flex items-center gap-3 pt-4 border-t border-slate-200">
                <img
                  :src="m.image"
                  :alt="m.name"
                  class="size-12 rounded-full object-cover ring-2 ring-white shrink-0 shadow-sm"
                />
                <div class="min-w-0">
                  <h3 class="text-sm font-bold text-slate-900 truncate">{{ m.name }}</h3>
                  <p class="text-xs text-brand-800 font-medium truncate">{{ m.business }}</p>
                  <p class="text-[11px] text-slate-500 truncate">{{ m.location }}</p>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      <!-- The 5 Daily Questions Feature Breakdown -->
      <section class="py-16 sm:py-24 bg-slate-50 border-b border-slate-200">
        <div class="max-w-6xl mx-auto px-4 sm:px-6 space-y-12">
          <div class="text-center max-w-2xl mx-auto space-y-3">
            <span class="text-xs font-bold uppercase tracking-wider text-brand-700">{{ content.fiveQuestionsEyebrow }}</span>
            <h2 class="text-2xl sm:text-4xl font-extrabold text-slate-900 tracking-tight">{{ content.fiveQuestionsTitle }}</h2>
            <p class="text-slate-600 text-sm sm:text-base">
              {{ content.fiveQuestionsDesc }}
            </p>
          </div>

          <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            <div
              v-for="q in questions"
              :key="q.number"
              class="rounded-2xl border border-slate-200 bg-white p-6 space-y-3 shadow-sm hover:shadow-md transition-shadow"
            >
              <div class="flex items-center justify-between">
                <div class="size-10 rounded-xl bg-brand-50 text-brand-800 flex items-center justify-center font-bold">
                  <AppIcon :name="q.icon" class="size-5" />
                </div>
                <span class="text-xs font-mono font-bold text-slate-400">{{ q.number }}</span>
              </div>
              <h3 class="text-base font-bold text-slate-900 pt-1">{{ q.question }}</h3>
              <p class="text-sm text-slate-600 leading-relaxed">{{ q.description }}</p>
            </div>
          </div>
        </div>
      </section>

      <!-- The Story Behind the Name ("Why Azaria") -->
      <section class="py-14 sm:py-20 bg-white border-b border-slate-200">
        <div class="max-w-4xl mx-auto px-4 sm:px-6">
          <div class="rounded-3xl border border-slate-200 bg-gradient-to-r from-brand-50/50 to-amber-50/40 p-8 sm:p-12 shadow-sm flex flex-col sm:flex-row items-center gap-8 text-left">
            <BrandMark class="size-24 shrink-0 shadow-sm rounded-2xl" />
            <div class="space-y-3">
              <div class="text-xs font-bold uppercase tracking-wider text-brand-800">{{ content.storyBadge }}</div>
              <h3 class="text-xl sm:text-2xl font-bold text-slate-950">{{ content.storyTitle }}</h3>
              <p class="text-slate-700 text-sm sm:text-base leading-relaxed">
                {{ content.storyP1 }}
              </p>
              <p class="text-slate-600 text-sm leading-relaxed">
                {{ content.storyP2 }}
              </p>
              <div class="pt-2">
                <RouterLink :to="{ name: 'about' }" class="text-sm font-bold text-brand-800 hover:text-brand-900 underline inline-flex items-center gap-1">
                  {{ content.storyLink }} &rarr;
                </RouterLink>
              </div>
            </div>
          </div>
        </div>
      </section>
    </main>

    <!-- Footer -->
    <footer class="bg-white border-t border-slate-200 py-10 text-xs text-slate-500">
      <div class="max-w-6xl mx-auto px-4 sm:px-6 flex flex-col sm:flex-row items-center justify-between gap-6">
        <div class="flex items-center gap-2.5">
          <BrandMark class="size-6" />
          <span class="font-bold text-slate-900 text-sm">{{ t('app.name') }}</span>
          <span class="text-slate-400">&bull;</span>
          <span>{{ t('app.tagline') }}</span>
        </div>
        <div class="flex flex-wrap items-center justify-center gap-6 font-medium text-slate-600">
          <RouterLink :to="{ name: 'about' }" class="hover:text-brand-800 transition-colors">About</RouterLink>
          <RouterLink :to="{ name: 'guide', params: { which: 'user' } }" class="hover:text-brand-800 transition-colors">User Guide</RouterLink>
          <RouterLink :to="{ name: 'login' }" class="hover:text-brand-800 transition-colors">{{ t('auth.signIn') }}</RouterLink>
          <RouterLink :to="{ name: 'signup' }" class="hover:text-brand-800 transition-colors">{{ t('auth.signUp') }}</RouterLink>
        </div>
        <div class="text-slate-400">
          &copy; 2026 Azaria. All rights reserved.
        </div>
      </div>
    </footer>
  </div>
</template>
