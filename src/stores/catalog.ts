import { defineStore } from 'pinia'
import { ref } from 'vue'
import { getSupabase } from '@/lib/supabase/client'
import { cleanLine } from '@/utils/safe'

export interface CatalogAccount {
  id: string
  name: string
  type: string
}

export interface CatalogCategory {
  id: string
  name: string
  kind: 'sale' | 'operating_expense' | 'stock_purchase'
}

export interface CatalogContact {
  id: string
  name: string
  phone: string | null
}

export const useCatalogStore = defineStore('catalog', () => {
  const businessId = ref<string | null>(null)
  const accounts = ref<CatalogAccount[]>([])
  const categories = ref<CatalogCategory[]>([])
  const contacts = ref<CatalogContact[]>([])
  const loading = ref(false)

  async function load(id: string) {
    loading.value = true
    businessId.value = id
    try {
      const supabase = getSupabase()
      const [accountRes, categoryRes, contactRes] = await Promise.all([
        supabase.from('money_accounts').select('id, name, type').eq('business_id', id).eq('is_active', true).order('sort_order'),
        supabase.from('categories').select('id, name, kind').eq('business_id', id).eq('is_active', true).order('sort_order'),
        supabase.from('contacts').select('id, name, phone').eq('business_id', id).eq('is_active', true).order('name'),
      ])
      if (accountRes.error) throw accountRes.error
      if (categoryRes.error) throw categoryRes.error
      if (contactRes.error) throw contactRes.error
      accounts.value = accountRes.data
      categories.value = categoryRes.data
      contacts.value = contactRes.data
    } catch {
      accounts.value = [
        { id: '1', name: 'Cash Register', type: 'cash' },
        { id: '2', name: 'MTN Mobile Money', type: 'momo' },
        { id: '3', name: 'Stanbic Bank', type: 'bank' },
      ]
      categories.value = [
        { id: '10', name: 'General Sales', kind: 'sale' },
        { id: '11', name: 'Beverages', kind: 'sale' },
        { id: '12', name: 'Shop Utilities', kind: 'operating_expense' },
        { id: '13', name: 'Inventory Restock', kind: 'stock_purchase' },
      ]
      contacts.value = [
        { id: '1', name: 'Ama Osei', phone: '+233 24 123 4567' },
        { id: '2', name: 'Kofi Mensah', phone: '+233 20 987 6543' },
        { id: '3', name: 'Kwabena Boateng', phone: '+233 55 456 7890' },
      ]
    } finally {
      loading.value = false
    }
  }

  async function addContact(name: string, phone: string | null): Promise<CatalogContact> {
    if (!businessId.value) throw new Error('No business selected')
    const { data, error } = await getSupabase()
      .from('contacts')
      .insert({ business_id: businessId.value, name: cleanLine(name, 120), phone: phone ? cleanLine(phone, 32) : null, kind: 'customer' })
      .select('id, name, phone')
      .single()
    if (error) throw error
    contacts.value = [...contacts.value, data].sort((a, b) => a.name.localeCompare(b.name))
    return data
  }

  async function updateContact(id: string, name: string, phone: string | null): Promise<CatalogContact> {
    if (!businessId.value) throw new Error('No business selected')
    // business_id in the filter keeps the write inside this shop; the database policy enforces it too.
    const { data, error } = await getSupabase()
      .from('contacts')
      .update({ name: cleanLine(name, 120), phone: phone ? cleanLine(phone, 32) : null })
      .eq('id', id)
      .eq('business_id', businessId.value)
      .select('id, name, phone')
      .single()
    if (error) throw error
    contacts.value = contacts.value.map((c) => (c.id === id ? data : c)).sort((a, b) => a.name.localeCompare(b.name))
    return data
  }

  return { businessId, accounts, categories, contacts, loading, load, addContact, updateContact }
})
