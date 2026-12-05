<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import { LOCALE_NAMES, persistLocale, SUPPORTED_LOCALES, type Locale } from '@/i18n'
import { useAuthStore } from '@/stores/auth'
import { initialsOf, MIN_FACES_IN_HERO, quoteFor, TESTIMONIALS, type ShopKind } from './testimonials'

const { t, locale } = useI18n()
const auth = useAuthStore()

const hasStories = TESTIMONIALS.length > 0
const heroFaces = TESTIMONIALS.filter((item) => item.photo)
const showFaces = heroFaces.length >= MIN_FACES_IN_HERO
const MADE_FOR_ICONS = ['sale', 'people', 'payment', 'shield'] as const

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
        'Built for market kiosks, provisions shops, food joints, and trade stalls. Track daily cash and Mobile Money, collect customer debts on time, and see clear daily reports — with no accounting words to learn, and sales you can record without network.',
      ctaPrimary: 'Create Your Shop — Free',
      openShop: 'Open Your Shop Dashboard',
      openShopShort: 'Open app',
      signUpShort: 'Sign up',
      autoSync: 'Auto-Sync Active',
      offlineReady: 'Offline-Ready',
      madeForTitle: 'Made for shops like yours',
      madeForSub: 'Provisions shops, hardware stalls, salons and food joints',
      facesTitle: 'Used by shop owners like these',
      facesSub: 'Read their own words below',
      storiesEyebrowMadeFor: 'Made for Shops Like Yours',
      storiesEyebrowReal: 'From Shops Using Azaria',
      storiesTitle: 'Built for traders who cannot afford to lose a single cedi.',
      storiesDescMadeFor: 'Three everyday problems, and what Azaria does about each one.',
      storiesDescReal: 'Shop owners who use Azaria, in their own words.',
      fiveQuestionsEyebrow: 'Simple Before Sophisticated',
      fiveQuestionsTitle: 'The essential questions you need to answer every night.',
      fiveQuestionsDesc: 'No chart of accounts. No debit-credit confusion. Just the critical financial truth about your enterprise.',
      resilienceTitle: 'Keeps Working When the Network Drops',
      resilienceDesc: 'When the network goes down, the sales and spending you record are saved on your phone first, then sent to your books as soon as the connection returns.',
      resiliencePill: 'Saved on your phone first',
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
        'Conçu pour les boutiques, marchands, maquis et ateliers artisanaux. Suivez les espèces et le Mobile Money, recouvrez les dettes clients et consultez des rapports clairs chaque jour — sans jargon comptable, et vos ventes s’enregistrent même sans réseau.',
      ctaPrimary: 'Créer votre boutique — Gratuit',
      openShop: 'Ouvrir votre tableau de bord',
      openShopShort: 'Ouvrir',
      signUpShort: 'S’inscrire',
      autoSync: 'Synchronisation active',
      offlineReady: 'Prêt hors ligne',
      madeForTitle: 'Conçu pour les boutiques comme la vôtre',
      madeForSub: 'Alimentations, quincailleries, salons de coiffure et maquis',
      facesTitle: 'Utilisé par des commerçants comme eux',
      facesSub: 'Lisez leurs propres mots plus bas',
      storiesEyebrowMadeFor: 'Conçu pour les boutiques comme la vôtre',
      storiesEyebrowReal: 'Des boutiques qui utilisent Azaria',
      storiesTitle: 'Conçu pour ceux qui ne peuvent pas se permettre de perdre un seul cedi.',
      storiesDescMadeFor: 'Trois problèmes de tous les jours, et ce qu’Azaria fait pour chacun.',
      storiesDescReal: 'Des commerçants qui utilisent Azaria, avec leurs propres mots.',
      fiveQuestionsEyebrow: 'Simple avant d’être sophistiqué',
      fiveQuestionsTitle: 'Les questions essentielles à vous poser chaque soir.',
      fiveQuestionsDesc: 'Pas de plan comptable. Pas de débit-crédit compliqué. Uniquement la réalité claire de vos finances.',
      resilienceTitle: 'Continue de fonctionner sans réseau',
      resilienceDesc: 'Quand le réseau tombe, les ventes et dépenses que vous saisissez sont d’abord gardées sur votre téléphone, puis envoyées dans vos comptes dès le retour du signal.',
      resiliencePill: 'Gardé d’abord sur votre téléphone',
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
      eyebrow: 'Nwoma a ɛyɛ adwuma berɛ a intanɛt nni hɔ',
      title1: 'Adetɔn biara a wɔakan.',
      title2: 'Sidi biara a ɛwɔ ne kwan so.',
      subtitle:
        'Wɔayɛ ama adwumayɛfoɔ, adwadifoɔ, aduanetɔnfoɔ ne nsaanodwumayɛfoɔ. Hunu sika a ɛwɔ wo nsam ne Mobile Money, na gye wo ka wɔ berɛ a ɛsɛ mu. Sɛ intanɛt nni hɔ mpo a, wobɛtumi atwerɛ w’adetɔn.',
      ctaPrimary: 'Bue Wo Sotɔɔ — Kwa',
      openShop: 'Bue Wo Sotɔɔ Dashboard',
      openShopShort: 'Bue app no',
      signUpShort: 'Bue akawnt',
      autoSync: 'Ɛsoma kɔ no ara pɛ',
      offlineReady: 'Ɛyɛ adwuma berɛ a intanɛt nni hɔ',
      madeForTitle: 'Wɔayɛ ama sotɔɔ te sɛ wo deɛ',
      madeForSub: 'Aduane sotɔɔ, dadeɛ nneɛma sotɔɔ, tikya ne aduanetɔnfoɔ',
      facesTitle: 'Sotɔɔ wuranom a wɔde di dwuma',
      facesSub: 'Kenkan wɔn ankasa nsɛm wɔ aseɛ hɔ',
      storiesEyebrowMadeFor: 'Wɔayɛ Ama Sotɔɔ Te Sɛ Wo Deɛ',
      storiesEyebrowReal: 'Sotɔɔ a Wɔde Azaria Di Dwuma',
      storiesTitle: 'Wɔayɛ ama adwadifoɔ a wɔmpɛ sɛ sidi baako mpo yera.',
      storiesDescMadeFor: 'Ɔhaw abiɛsa a ɛba da biara, ne deɛ Azaria yɛ wɔ ho.',
      storiesDescReal: 'Sotɔɔ wuranom a wɔde Azaria di dwuma, wɔn ankasa nsɛm.',
      fiveQuestionsEyebrow: 'Ɛnyɛ Den, Nanso Ɛkɔ Akyire',
      fiveQuestionsTitle: 'Nsɛmmisa a ɛsɛ sɛ wobua anadwo biara.',
      fiveQuestionsDesc: 'Accounting nsɛm a ɛyɛ den nni mu. Nokorɛ a ɛfa wo sika ho pɛpɛɛpɛ.',
      resilienceTitle: 'Ɛyɛ Adwuma Berɛ a Intanɛt Nni Hɔ',
      resilienceDesc: 'Sɛ intanɛt kɔ a, adetɔn ne sika a wotua no kora wɔ wo fon mu kan, na sɛ intanɛt san ba a, ɛsoma kɔ wo nkrataa mu.',
      resiliencePill: 'Ɛkora wɔ wo fon mu kan',
      storyBadge: 'Deɛ Edin No Kyerɛ',
      storyTitle: 'Adɛn nti na wɔfrɛ no Azaria?',
      storyP1: 'Edin no firi Azaria (Abednego) a wɔto no guu ogya fononoo no mu wɔ Daniel nwoma no mu nanso biribiara anyɛ no; ogya wisie mpo anka ne ntoma. Edin no kyerɛ sɛ "Awurade aboa".',
      storyP2: 'Adwuma a obi yɛ bɛtumi ayɛ sɛ ogya fononoo saa: nneɛma boɔ yɛ den, adetɔfoɔ ntua ka ntɛm, na adwennwene dɔɔso. Ntwerɛeɛ a ɛmu da hɔ na ɛma wode wo nsa si deɛ woayɛ no so nkakrankakra.',
      storyLink: 'Kenkan Azaria abakɔsɛm no nyinaa',
      finalTitle: 'Fa wo sotɔɔ sika nhyehyɛeɛ to wo nsam anadwo yi.',
      finalSubtitle: 'Ɛnhia sɛ wokɔ sukuu kɔsua nkontabuo. Mfidie a ne boɔ yɛ den biara ho nhia. Wo fon nko ara na wode bɛhunu sɛdeɛ wo sika rekɔ.',
      sampleSaleLabel: 'Adetɔn Ɛnnɛ',
      sampleTxns: 'Adetɔn 8 a wɔatwerɛ',
      sampleMoneyLabel: 'Sika a Ɛwɔ Hɔ',
      sampleMoneySub: 'Nsam sika + MoMo + Sikakorabea',
      sampleDebtLabel: 'Adetɔfoɔ Ka',
      sampleDebtSub: 'Adetɔfoɔ 3 de wo ka',
    },
  }
  return dict[loc] || dict.en
})

type CardIcon = 'people' | 'shield' | 'payment'
interface ShopCase {
  kind: ShopKind
  tag: string
  problem: string
  answer: string
  forWho: string
  benefit: string
  icon: CardIcon
}

// What Azaria does for each kind of shop. Every line describes the app as it is; no people, no quotes.
const shopCases = computed<ShopCase[]>(() => {
  const loc = (locale.value as Locale) || 'en'
  if (loc === 'fr') {
    return [
      {
        kind: 'retail',
        tag: 'Alimentation et chambres froides',
        problem: 'Les clients prennent à crédit, et le cahier se mouille ou se perd.',
        answer: 'Notez chaque vente à crédit au nom du client. Azaria montre qui vous doit et combien, et vous notez chaque remboursement, même partiel.',
        forWho: 'Pour les boutiques qui vendent à crédit',
        benefit: 'Qui vous doit, toujours à jour',
        icon: 'people',
      },
      {
        kind: 'hardware',
        tag: 'Quincaillerie et pièces',
        problem: 'La pluie tombe sur le marché et le réseau coupe.',
        answer: 'Continuez à noter vos ventes. Azaria les garde sur votre téléphone et les envoie dans vos comptes au retour du réseau.',
        forWho: 'Pour les étals où le réseau est faible',
        benefit: 'Gardé d’abord sur votre téléphone',
        icon: 'shield',
      },
      {
        kind: 'salon',
        tag: 'Salons et services',
        problem: 'Espèces et MoMo arrivent toute la journée, et faire les comptes le soir prend une heure.',
        answer: 'Choisissez espèces ou MoMo à chaque vente. Azaria garde les deux séparés : vous voyez ce qui est dans la caisse et ce qui est sur le téléphone.',
        forWho: 'Pour ceux qui sont payés par MoMo',
        benefit: 'Espèces et MoMo séparés',
        icon: 'payment',
      },
    ]
  }
  if (loc === 'tw') {
    return [
      {
        kind: 'retail',
        tag: 'Aduane sotɔɔ ne coldstore',
        problem: 'Adetɔfoɔ fa nneɛma firi, na nwoma a wotwerɛ mu no fɔ anaa ɛyera.',
        answer: 'Twerɛ firi biara wɔ odetɔni no din aseɛ. Azaria kyerɛ wo deɛ ɔde wo ka ne ne dodoɔ, na wotwerɛ sika biara a ɔtua, kakra mpo.',
        forWho: 'Ma sotɔɔ a wɔtɔn firi',
        benefit: 'Deɛ ɔde wo ka da hɔ pefee berɛ biara',
        icon: 'people',
      },
      {
        kind: 'hardware',
        tag: 'Dadeɛ nneɛma ne spare parts',
        problem: 'Nsuo tɔ wɔ dwam na intanɛt kɔ.',
        answer: 'Kɔ so twerɛ w’adetɔn. Azaria kora wɔ wo fon so, na sɛ intanɛt san ba a, ɛsoma kɔ wo nkrataa mu.',
        forWho: 'Ma dwam a intanɛt nyɛ den',
        benefit: 'Ɛkora wɔ wo fon mu kan',
        icon: 'shield',
      },
      {
        kind: 'salon',
        tag: 'Tikya ne nnwuma afoforo',
        problem: 'Nsam sika ne MoMo ba da mu no nyinaa, na anadwo wobu ho akontaa a ɛgye dɔnhwere baako.',
        answer: 'Paw nsam sika anaa MoMo wɔ adetɔn biara ho. Azaria te mmienu no mu, enti wohunu deɛ ɛwɔ adaka mu ne deɛ ɛwɔ fon so.',
        forWho: 'Ma wɔn a wɔgye MoMo',
        benefit: 'Nsam sika ne MoMo mfra',
        icon: 'payment',
      },
    ]
  }
  return [
    {
      kind: 'retail',
      tag: 'Provisions & Coldstores',
      problem: 'Customers take goods on credit, and the exercise book gets wet or lost.',
      answer: 'Record each credit sale under the customer’s name. Azaria shows who owes you and how much, and you record every payment back, even part payments.',
      forWho: 'For shops that sell on credit',
      benefit: 'Who owes you, always up to date',
      icon: 'people',
    },
    {
      kind: 'hardware',
      tag: 'Hardware & Spares',
      problem: 'Rain hits the market and the network goes off.',
      answer: 'Keep recording sales. Azaria keeps them on your phone and sends them to your books when the network comes back.',
      forWho: 'For stalls with weak network',
      benefit: 'Saved on your phone first',
      icon: 'shield',
    },
    {
      kind: 'salon',
      tag: 'Salons & Services',
      problem: 'Cash and MoMo come in all day, and balancing both at night takes an hour.',
      answer: 'Pick cash or MoMo with each sale. Azaria keeps the two apart, so you see what is in the drawer and what is on the phone.',
      forWho: 'For businesses paid by MoMo',
      benefit: 'Cash and MoMo kept apart',
      icon: 'payment',
    },
  ]
})

const kindTag = computed(() => {
  const byKind = Object.fromEntries(shopCases.value.map((c) => [c.kind, c.tag])) as Partial<Record<ShopKind, string>>
  return (kind: ShopKind) => byKind[kind] ?? ''
})

const stories = computed(() =>
  TESTIMONIALS.map((item) => ({
    ...item,
    text: quoteFor(item, (locale.value as Locale) || 'en'),
    initials: initialsOf(item.name),
    tag: kindTag.value(item.kind),
  })),
)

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
        description: 'Rapports du jour, de la semaine et du mois, et téléchargements PDF et Excel en un geste.',
        icon: 'report' as const,
      },
      {
        number: '06',
        question: "L'application fonctionne-t-elle sans connexion ?",
        description: 'Oui. Les ventes et dépenses saisies sans réseau restent sur votre téléphone, puis sont envoyées dans vos comptes au retour du signal.',
        icon: 'shield' as const,
      },
    ]
  }
  if (loc === 'tw') {
    return [
      {
        number: '01',
        question: 'Nneɛma a metɔneeɛ ɛnnɛ no, ne boɔ yɛ sɛn?',
        description: 'Twerɛ adetɔn biara wɔ simma kakra bi mu: nsam sika, MoMo anaa firi.',
        icon: 'sale' as const,
      },
      {
        number: '02',
        question: 'Sika a ɛwɔ me nsam ne me MoMo so yɛ sɛn pɛpɛɛpɛ?',
        description: 'Hunu sika a ɛwɔ wo nsam, wo MoMo so ne sikakorabea mu pefee da biara.',
        icon: 'payment' as const,
      },
      {
        number: '03',
        question: 'Hwan na ɔde me sotɔɔ ka, na ɛyɛ sɛn?',
        description: 'Twerɛ firi biara a obi afa, na gye wo sika wɔ berɛ a ɛsɛ mu a wo werɛ remfiri.',
        icon: 'people' as const,
      },
      {
        number: '04',
        question: 'Ɛhe na me sika no nyinaa kɔ ankasa?',
        description: 'Hunu sika a wode tɔɔ nneɛma foforo, dan ka ne kanea ka, a biribiara renyɛ basabasa.',
        icon: 'expense' as const,
      },
      {
        number: '05',
        question: 'Me sotɔɔ yi renyin ampa anaa?',
        description: 'Da biara amanneɛbɔ a ɛba n’ankasa, ne PDF ne Excel nkrataa a wotumi twe de kyerɛ afoforo.',
        icon: 'report' as const,
      },
      {
        number: '06',
        question: 'Sɛ intanɛt kɔ mpo a, ɛbɛyɛ adwuma yie anaa?',
        description: 'Sɛ kanea dum anaa intanɛt twa mpo a, wotumi tɔn wo nneɛma na ɛkora wɔ wo fon so, na sɛ intanɛt san ba a ɛsoma kɔ n’ankasa.',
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
      description: 'Daily, weekly and monthly reports, and one-tap PDF and Excel downloads you can share.',
      icon: 'report' as const,
    },
    {
      number: '06',
      question: 'Will it work without reliable internet?',
      description: 'Yes. Sales and spending you record without network are kept on your phone, then sent to your books when the connection returns.',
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
              :aria-label="t('profile.language')"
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
              <span class="sm:hidden">{{ content.openShopShort }} &rarr;</span>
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
              <span class="sm:hidden">{{ content.signUpShort }}</span>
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

              <!-- Who it is for: real faces once there are enough stories with photos, otherwise kinds of shop -->
              <div class="pt-6 border-t border-slate-200/80 flex items-center gap-4" data-testid="welcome-made-for">
                <div v-if="showFaces" class="flex -space-x-2.5 shrink-0">
                  <img
                    v-for="item in heroFaces.slice(0, 4)"
                    :key="item.name"
                    :src="item.photo"
                    :alt="item.name"
                    class="inline-block size-10 rounded-full ring-2 ring-white object-cover shadow-sm"
                  />
                </div>
                <div v-else class="flex -space-x-2 shrink-0" aria-hidden="true">
                  <span
                    v-for="icon in MADE_FOR_ICONS"
                    :key="icon"
                    class="inline-flex size-10 items-center justify-center rounded-full ring-2 ring-white bg-brand-100 text-brand-800 shadow-sm"
                  >
                    <AppIcon :name="icon" class="size-5" />
                  </span>
                </div>
                <div class="text-xs text-slate-600 min-w-0">
                  <p class="font-bold text-slate-900">{{ showFaces ? content.facesTitle : content.madeForTitle }}</p>
                  <p class="text-slate-600">{{ showFaces ? content.facesSub : content.madeForSub }}</p>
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

      <!-- Stories: real shop owners in their own words (testimonials.ts), or what Azaria does for each kind of shop -->
      <section class="py-16 sm:py-24 bg-white border-b border-slate-200" data-testid="welcome-stories">
        <div class="max-w-6xl mx-auto px-4 sm:px-6 space-y-12">
          <div class="text-center max-w-2xl mx-auto space-y-3">
            <span class="text-xs font-bold uppercase tracking-wider text-brand-700">
              {{ hasStories ? content.storiesEyebrowReal : content.storiesEyebrowMadeFor }}
            </span>
            <h2 class="text-2xl sm:text-4xl font-extrabold text-slate-900 tracking-tight">{{ content.storiesTitle }}</h2>
            <p class="text-slate-600 text-sm sm:text-base">
              {{ hasStories ? content.storiesDescReal : content.storiesDescMadeFor }}
            </p>
          </div>

          <div v-if="hasStories" class="grid grid-cols-1 md:grid-cols-3 gap-8">
            <figure
              v-for="item in stories"
              :key="item.name"
              class="rounded-2xl border border-slate-200 bg-slate-50/60 p-6 flex flex-col justify-between gap-6 hover:shadow-md hover:border-brand-200 transition-all"
            >
              <div class="space-y-4">
                <span
                  v-if="item.tag"
                  class="inline-block text-[11px] font-semibold tracking-wide uppercase px-2.5 py-1 rounded-md bg-brand-100 text-brand-900"
                >
                  {{ item.tag }}
                </span>
                <blockquote class="text-sm text-slate-700 leading-relaxed italic">&ldquo;{{ item.text }}&rdquo;</blockquote>
              </div>
              <figcaption class="flex items-center gap-3 pt-4 border-t border-slate-200">
                <img
                  v-if="item.photo"
                  :src="item.photo"
                  :alt="item.name"
                  class="size-12 rounded-full object-cover ring-2 ring-white shrink-0 shadow-sm"
                />
                <span
                  v-else
                  class="inline-flex size-12 items-center justify-center rounded-full bg-brand-700 text-white text-sm font-bold shrink-0"
                  aria-hidden="true"
                >
                  {{ item.initials }}
                </span>
                <div class="min-w-0">
                  <p class="text-sm font-bold text-slate-900 truncate">{{ item.name }}</p>
                  <p class="text-xs text-brand-800 font-medium truncate">{{ item.business }}</p>
                  <p class="text-[11px] text-slate-500 truncate">{{ item.place }}</p>
                </div>
              </figcaption>
            </figure>
          </div>

          <div v-else class="grid grid-cols-1 md:grid-cols-3 gap-8">
            <article
              v-for="c in shopCases"
              :key="c.kind"
              class="rounded-2xl border border-slate-200 bg-slate-50/60 p-6 flex flex-col justify-between gap-6 hover:shadow-md hover:border-brand-200 transition-all"
            >
              <div class="space-y-4">
                <span class="inline-block text-[11px] font-semibold tracking-wide uppercase px-2.5 py-1 rounded-md bg-brand-100 text-brand-900">
                  {{ c.tag }}
                </span>
                <h3 class="text-base font-bold text-slate-900 leading-snug">{{ c.problem }}</h3>
                <p class="text-sm text-slate-700 leading-relaxed">{{ c.answer }}</p>
              </div>
              <div class="flex items-center gap-3 pt-4 border-t border-slate-200">
                <span class="inline-flex size-12 items-center justify-center rounded-full bg-brand-700 text-white shrink-0" aria-hidden="true">
                  <AppIcon :name="c.icon" class="size-6" />
                </span>
                <div class="min-w-0">
                  <p class="text-sm font-bold text-slate-900">{{ c.forWho }}</p>
                  <p class="text-xs text-brand-800 font-medium">{{ c.benefit }}</p>
                </div>
              </div>
            </article>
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
                <span class="text-xs font-mono font-bold text-slate-500">{{ q.number }}</span>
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
          <span class="text-slate-500" aria-hidden="true">&bull;</span>
          <span>{{ t('app.tagline') }}</span>
        </div>
        <div class="flex flex-wrap items-center justify-center gap-6 font-medium text-slate-600">
          <RouterLink :to="{ name: 'about' }" class="hover:text-brand-800 transition-colors">About</RouterLink>
          <RouterLink :to="{ name: 'guide', params: { which: 'user' } }" class="hover:text-brand-800 transition-colors">User Guide</RouterLink>
          <RouterLink :to="{ name: 'login' }" class="hover:text-brand-800 transition-colors">{{ t('auth.signIn') }}</RouterLink>
          <RouterLink :to="{ name: 'signup' }" class="hover:text-brand-800 transition-colors">{{ t('auth.signUp') }}</RouterLink>
        </div>
        <div class="text-slate-500">
          &copy; 2026 Azaria. All rights reserved.
        </div>
      </div>
    </footer>
  </div>
</template>
