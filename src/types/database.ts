
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "graphql_public": {
          Tables: {
            [_ in never]: never
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "graphql":
{ Args: { "extensions"?: Json,"operationName"?: string,"query"?: string,"variables"?: Json }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        },"public": {
          Tables: {
            "account_manager_settings": {
                  Row: {
                    "default_percent": number,"earning_months": number | null,"hold_days": number,"id": boolean,"min_payout_minor": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "default_percent"?: number,"earning_months"?: number | null,"hold_days"?: number,"id"?: boolean,"min_payout_minor"?: number,"updated_at"?: string
                  }
                  Update: {
                    "default_percent"?: number,"earning_months"?: number | null,"hold_days"?: number,"id"?: boolean,"min_payout_minor"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"account_managers": {
                  Row: {
                    "active": boolean,"added_by": string | null,"code": string,"created_at": string,"note": string | null,"percent": number | null,"updated_at": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"added_by"?: string | null,"code": string,"created_at"?: string,"note"?: string | null,"percent"?: number | null,"updated_at"?: string,"user_id": string
                  }
                  Update: {
                    "active"?: boolean,"added_by"?: string | null,"code"?: string,"created_at"?: string,"note"?: string | null,"percent"?: number | null,"updated_at"?: string,"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"attachments": {
                  Row: {
                    "business_id": string,"created_at": string,"created_by": string,"id": string,"mime_type": string,"size_bytes": number,"storage_path": string,"transaction_id": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"created_by": string,"id"?: string,"mime_type": string,"size_bytes": number,"storage_path": string,"transaction_id"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"created_by"?: string,"id"?: string,"mime_type"?: string,"size_bytes"?: number,"storage_path"?: string,"transaction_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "attachments_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "attachments_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"audit_events": {
                  Row: {
                    "action": string,"actor_id": string | null,"business_id": string | null,"created_at": string,"data": Json | null,"entity_id": string | null,"entity_type": string | null,"id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "action": string,"actor_id"?: string | null,"business_id"?: string | null,"created_at"?: string,"data"?: Json | null,"entity_id"?: string | null,"entity_type"?: string | null,"id"?: string
                  }
                  Update: {
                    "action"?: string,"actor_id"?: string | null,"business_id"?: string | null,"created_at"?: string,"data"?: Json | null,"entity_id"?: string | null,"entity_type"?: string | null,"id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "audit_events_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"billing_events": {
                  Row: {
                    "event_key": string,"event_type": string,"id": string,"payload": NonNullable<Json>,"processed_at": string | null,"received_at": string,"reference": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "event_key": string,"event_type": string,"id"?: string,"payload": NonNullable<Json>,"processed_at"?: string | null,"received_at"?: string,"reference"?: string | null
                  }
                  Update: {
                    "event_key"?: string,"event_type"?: string,"id"?: string,"payload"?: NonNullable<Json>,"processed_at"?: string | null,"received_at"?: string,"reference"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"billing_payments": {
                  Row: {
                    "amount_minor": number,"business_id": string,"channel": string | null,"created_at": string,"created_by": string | null,"currency_code": string,"discount_code_id": string | null,"id": string,"list_amount_minor": number,"months": number,"paid_at": string | null,"percent_off": number,"product_code": string,"reference": string,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"channel"?: string | null,"created_at"?: string,"created_by"?: string | null,"currency_code": string,"discount_code_id"?: string | null,"id"?: string,"list_amount_minor": number,"months": number,"paid_at"?: string | null,"percent_off"?: number,"product_code": string,"reference": string,"status"?: string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"channel"?: string | null,"created_at"?: string,"created_by"?: string | null,"currency_code"?: string,"discount_code_id"?: string | null,"id"?: string,"list_amount_minor"?: number,"months"?: number,"paid_at"?: string | null,"percent_off"?: number,"product_code"?: string,"reference"?: string,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "billing_payments_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "billing_payments_discount_code_id_fkey"
      columns: ["discount_code_id"]
isOneToOne: false
      referencedRelation: "discount_codes"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "billing_payments_product_code_fkey"
      columns: ["product_code"]
isOneToOne: false
      referencedRelation: "billing_products"
      referencedColumns: ["code"]
    }
                  ]
                },"billing_products": {
                  Row: {
                    "active": boolean,"amount_minor": number,"code": string,"currency_code": string,"months": number,"sort_order": number
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"amount_minor": number,"code": string,"currency_code"?: string,"months": number,"sort_order"?: number
                  }
                  Update: {
                    "active"?: boolean,"amount_minor"?: number,"code"?: string,"currency_code"?: string,"months"?: number,"sort_order"?: number
                  }
                  Relationships: [
                    
                  ]
                },"billing_settings": {
                  Row: {
                    "id": boolean,"payments_on": boolean,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "id"?: boolean,"payments_on"?: boolean,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "id"?: boolean,"payments_on"?: boolean,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"business_branding": {
                  Row: {
                    "business_id": string,"colour": string | null,"hide_footer": boolean,"logo": string | null,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"colour"?: string | null,"hide_footer"?: boolean,"logo"?: string | null,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"colour"?: string | null,"hide_footer"?: boolean,"logo"?: string | null,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_branding_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_entitlements": {
                  Row: {
                    "business_id": string,"plus_until": string | null,"trial_used": boolean,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"plus_until"?: string | null,"trial_used"?: boolean,"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"plus_until"?: string | null,"trial_used"?: boolean,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_entitlements_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_features": {
                  Row: {
                    "business_id": string,"enabled_at": string,"enabled_by": string | null,"feature": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"enabled_at"?: string,"enabled_by"?: string | null,"feature": string
                  }
                  Update: {
                    "business_id"?: string,"enabled_at"?: string,"enabled_by"?: string | null,"feature"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_features_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_free_plus": {
                  Row: {
                    "business_id": string,"created_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_free_plus_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_memberships": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"invited_email": string | null,"role": Database["public"]['Enums']["business_role"],"status": Database["public"]['Enums']["membership_status"],"updated_at": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"invited_email"?: string | null,"role"?: Database["public"]['Enums']["business_role"],"status"?: Database["public"]['Enums']["membership_status"],"updated_at"?: string,"user_id": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"invited_email"?: string | null,"role"?: Database["public"]['Enums']["business_role"],"status"?: Database["public"]['Enums']["membership_status"],"updated_at"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_memberships_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_pay_details": {
                  Row: {
                    "account_name": string | null,"account_number": string | null,"bank_branch": string | null,"bank_name": string | null,"business_id": string,"momo_name": string | null,"momo_number": string | null,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "account_name"?: string | null,"account_number"?: string | null,"bank_branch"?: string | null,"bank_name"?: string | null,"business_id": string,"momo_name"?: string | null,"momo_number"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "account_name"?: string | null,"account_number"?: string | null,"bank_branch"?: string | null,"bank_name"?: string | null,"business_id"?: string,"momo_name"?: string | null,"momo_number"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_pay_details_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_payment_switches": {
                  Row: {
                    "business_id": string,"payments_on": boolean,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"payments_on": boolean,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"payments_on"?: boolean,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_payment_switches_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_plus_switches": {
                  Row: {
                    "business_id": string,"plus_on": boolean,"reason": string,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"plus_on": boolean,"reason": string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"plus_on"?: boolean,"reason"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_plus_switches_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_preferences": {
                  Row: {
                    "business_id": string,"settings": NonNullable<Json>,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"settings"?: NonNullable<Json>,"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"settings"?: NonNullable<Json>,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_preferences_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"business_statement_shares": {
                  Row: {
                    "business_id": string,"created_at": string,"created_by": string | null,"id": string,"months": number,"revoked_at": string | null,"snapshot": NonNullable<Json>,"token": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"months": number,"revoked_at"?: string | null,"snapshot": NonNullable<Json>,"token": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"months"?: number,"revoked_at"?: string | null,"snapshot"?: NonNullable<Json>,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "business_statement_shares_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"businesses": {
                  Row: {
                    "books_closed_on": string | null,"business_type": string,"country_code": string,"created_at": string,"created_by": string,"currency_code": string,"id": string,"minor_unit": number,"name": string,"phone": string | null,"status": string,"timezone": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "books_closed_on"?: string | null,"business_type"?: string,"country_code": string,"created_at"?: string,"created_by": string,"currency_code": string,"id"?: string,"minor_unit"?: number,"name": string,"phone"?: string | null,"status"?: string,"timezone": string,"updated_at"?: string
                  }
                  Update: {
                    "books_closed_on"?: string | null,"business_type"?: string,"country_code"?: string,"created_at"?: string,"created_by"?: string,"currency_code"?: string,"id"?: string,"minor_unit"?: number,"name"?: string,"phone"?: string | null,"status"?: string,"timezone"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"categories": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"is_active": boolean,"kind": Database["public"]['Enums']["category_kind"],"name": string,"sort_order": number,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"is_active"?: boolean,"kind": Database["public"]['Enums']["category_kind"],"name": string,"sort_order"?: number,"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"is_active"?: boolean,"kind"?: Database["public"]['Enums']["category_kind"],"name"?: string,"sort_order"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "categories_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"collect_settings": {
                  Row: {
                    "business_id": string,"momo_name": string | null,"momo_number": string | null,"remind_every_days": number,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"momo_name"?: string | null,"momo_number"?: string | null,"remind_every_days"?: number,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"momo_name"?: string | null,"momo_number"?: string | null,"remind_every_days"?: number,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "collect_settings_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"commissions": {
                  Row: {
                    "account_manager_id": string,"amount_minor": number,"base_amount_minor": number,"business_id": string,"cancel_reason": string | null,"created_at": string,"currency_code": string,"id": string,"paid_out_at": string | null,"paid_out_by": string | null,"payable_at": string,"payment_id": string,"payout_reference": string | null,"percent": number,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "account_manager_id": string,"amount_minor": number,"base_amount_minor": number,"business_id": string,"cancel_reason"?: string | null,"created_at"?: string,"currency_code": string,"id"?: string,"paid_out_at"?: string | null,"paid_out_by"?: string | null,"payable_at": string,"payment_id": string,"payout_reference"?: string | null,"percent": number,"status"?: string
                  }
                  Update: {
                    "account_manager_id"?: string,"amount_minor"?: number,"base_amount_minor"?: number,"business_id"?: string,"cancel_reason"?: string | null,"created_at"?: string,"currency_code"?: string,"id"?: string,"paid_out_at"?: string | null,"paid_out_by"?: string | null,"payable_at"?: string,"payment_id"?: string,"payout_reference"?: string | null,"percent"?: number,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "commissions_account_manager_id_fkey"
      columns: ["account_manager_id"]
isOneToOne: false
      referencedRelation: "account_managers"
      referencedColumns: ["user_id"]
    },{
      foreignKeyName: "commissions_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "commissions_payment_id_fkey"
      columns: ["payment_id"]
isOneToOne: true
      referencedRelation: "billing_payments"
      referencedColumns: ["id"]
    }
                  ]
                },"contacts": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"is_active": boolean,"kind": string,"name": string,"notes": string | null,"phone": string | null,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"is_active"?: boolean,"kind"?: string,"name": string,"notes"?: string | null,"phone"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"is_active"?: boolean,"kind"?: string,"name"?: string,"notes"?: string | null,"phone"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "contacts_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"credit_allocations": {
                  Row: {
                    "amount_minor": number,"business_id": string,"created_at": string,"id": string,"receivable_id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"created_at"?: string,"id"?: string,"receivable_id": string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"created_at"?: string,"id"?: string,"receivable_id"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "credit_allocations_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "credit_allocations_receivable_id_fkey"
      columns: ["receivable_id"]
isOneToOne: false
      referencedRelation: "receivables"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "credit_allocations_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"customer_deposits": {
                  Row: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at": string,"created_by": string,"currency_code": string,"id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at"?: string,"created_by": string,"currency_code": string,"id"?: string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"contact_id"?: string,"created_at"?: string,"created_by"?: string,"currency_code"?: string,"id"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "customer_deposits_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "customer_deposits_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "customer_deposits_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"customer_statement_shares": {
                  Row: {
                    "business_id": string,"contact_id": string,"created_at": string,"created_by": string | null,"id": string,"revoked_at": string | null,"token": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"contact_id": string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"revoked_at"?: string | null,"token": string
                  }
                  Update: {
                    "business_id"?: string,"contact_id"?: string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"revoked_at"?: string | null,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "customer_statement_shares_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "customer_statement_shares_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    }
                  ]
                },"day_closes": {
                  Row: {
                    "adjustment_transaction_id": string | null,"business_date": string,"business_id": string,"closed_by": string | null,"counted_minor": number,"created_at": string,"expected_minor": number,"id": string,"money_account_id": string,"note": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "adjustment_transaction_id"?: string | null,"business_date": string,"business_id": string,"closed_by"?: string | null,"counted_minor": number,"created_at"?: string,"expected_minor": number,"id"?: string,"money_account_id": string,"note"?: string | null
                  }
                  Update: {
                    "adjustment_transaction_id"?: string | null,"business_date"?: string,"business_id"?: string,"closed_by"?: string | null,"counted_minor"?: number,"created_at"?: string,"expected_minor"?: number,"id"?: string,"money_account_id"?: string,"note"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "day_closes_adjustment_transaction_id_fkey"
      columns: ["adjustment_transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "day_closes_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "day_closes_money_account_id_fkey"
      columns: ["money_account_id"]
isOneToOne: false
      referencedRelation: "money_accounts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "day_closes_money_account_id_fkey"
      columns: ["money_account_id"]
isOneToOne: false
      referencedRelation: "v_account_balances"
      referencedColumns: ["money_account_id"]
    }
                  ]
                },"debt_reminders": {
                  Row: {
                    "business_id": string,"contact_id": string,"id": string,"sent_at": string,"sent_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"contact_id": string,"id"?: string,"sent_at"?: string,"sent_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"contact_id"?: string,"id"?: string,"sent_at"?: string,"sent_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "debt_reminders_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "debt_reminders_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    }
                  ]
                },"deposit_uses": {
                  Row: {
                    "amount_minor": number,"business_id": string,"created_at": string,"deposit_id": string,"id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"created_at"?: string,"deposit_id": string,"id"?: string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"created_at"?: string,"deposit_id"?: string,"id"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "deposit_uses_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "deposit_uses_deposit_id_fkey"
      columns: ["deposit_id"]
isOneToOne: false
      referencedRelation: "customer_deposits"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "deposit_uses_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"discount_codes": {
                  Row: {
                    "active": boolean,"code": string,"created_at": string,"created_by": string | null,"id": string,"max_uses": number | null,"note": string | null,"percent_off": number,"valid_until": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "active"?: boolean,"code": string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"max_uses"?: number | null,"note"?: string | null,"percent_off": number,"valid_until"?: string | null
                  }
                  Update: {
                    "active"?: boolean,"code"?: string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"max_uses"?: number | null,"note"?: string | null,"percent_off"?: number,"valid_until"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"document_counters": {
                  Row: {
                    "business_id": string,"kind": string,"last_number": number
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"kind": string,"last_number"?: number
                  }
                  Update: {
                    "business_id"?: string,"kind"?: string,"last_number"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "document_counters_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"document_shares": {
                  Row: {
                    "business_id": string,"created_at": string,"created_by": string,"document_id": string,"id": string,"revoked_at": string | null,"revoked_by": string | null,"token": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"created_by": string,"document_id": string,"id"?: string,"revoked_at"?: string | null,"revoked_by"?: string | null,"token": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"created_by"?: string,"document_id"?: string,"id"?: string,"revoked_at"?: string | null,"revoked_by"?: string | null,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "document_shares_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "document_shares_document_id_fkey"
      columns: ["document_id"]
isOneToOne: false
      referencedRelation: "documents"
      referencedColumns: ["id"]
    }
                  ]
                },"documents": {
                  Row: {
                    "business_date": string,"business_id": string,"business_name": string,"client_operation_id": string,"contact_name": string | null,"created_at": string,"created_by": string,"currency_code": string,"description": string | null,"display_number": string,"id": string,"kind": string,"number": number,"outstanding_minor": number,"received_minor": number,"status": string,"total_minor": number,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_date": string,"business_id": string,"business_name": string,"client_operation_id": string,"contact_name"?: string | null,"created_at"?: string,"created_by": string,"currency_code": string,"description"?: string | null,"display_number": string,"id"?: string,"kind": string,"number": number,"outstanding_minor": number,"received_minor": number,"status"?: string,"total_minor": number,"transaction_id": string
                  }
                  Update: {
                    "business_date"?: string,"business_id"?: string,"business_name"?: string,"client_operation_id"?: string,"contact_name"?: string | null,"created_at"?: string,"created_by"?: string,"currency_code"?: string,"description"?: string | null,"display_number"?: string,"id"?: string,"kind"?: string,"number"?: number,"outstanding_minor"?: number,"received_minor"?: number,"status"?: string,"total_minor"?: number,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "documents_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "documents_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"email_confirmations": {
                  Row: {
                    "confirmed_at": string,"email": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "confirmed_at"?: string,"email": string,"user_id": string
                  }
                  Update: {
                    "confirmed_at"?: string,"email"?: string,"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"expense_lines": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"line_minor": number,"name": string,"position": number,"previous_cost_minor": number | null,"quantity": number,"stock_item_id": string | null,"transaction_id": string,"unit_price_minor": number
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"line_minor": number,"name": string,"position": number,"previous_cost_minor"?: number | null,"quantity": number,"stock_item_id"?: string | null,"transaction_id": string,"unit_price_minor": number
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"line_minor"?: number,"name"?: string,"position"?: number,"previous_cost_minor"?: number | null,"quantity"?: number,"stock_item_id"?: string | null,"transaction_id"?: string,"unit_price_minor"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "expense_lines_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "expense_lines_stock_item_id_fkey"
      columns: ["stock_item_id"]
isOneToOne: false
      referencedRelation: "stock_items"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "expense_lines_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"loan_repayments": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"loan_id": string,"principal_minor": number,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"loan_id": string,"principal_minor": number,"transaction_id": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"loan_id"?: string,"principal_minor"?: number,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "loan_repayments_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "loan_repayments_loan_id_fkey"
      columns: ["loan_id"]
isOneToOne: false
      referencedRelation: "loans"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "loan_repayments_loan_id_fkey"
      columns: ["loan_id"]
isOneToOne: false
      referencedRelation: "v_loan_balances"
      referencedColumns: ["loan_id"]
    },{
      foreignKeyName: "loan_repayments_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"loans": {
                  Row: {
                    "business_id": string,"created_at": string,"created_by": string,"currency_code": string,"id": string,"lender_name": string,"note": string | null,"principal_minor": number,"taken_on": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"created_by": string,"currency_code": string,"id"?: string,"lender_name": string,"note"?: string | null,"principal_minor": number,"taken_on": string,"transaction_id": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"created_by"?: string,"currency_code"?: string,"id"?: string,"lender_name"?: string,"note"?: string | null,"principal_minor"?: number,"taken_on"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "loans_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "loans_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"money_accounts": {
                  Row: {
                    "business_id": string,"created_at": string,"currency_code": string,"id": string,"is_active": boolean,"is_default": boolean,"name": string,"sort_order": number,"type": Database["public"]['Enums']["account_type"],"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"currency_code": string,"id"?: string,"is_active"?: boolean,"is_default"?: boolean,"name": string,"sort_order"?: number,"type": Database["public"]['Enums']["account_type"],"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"currency_code"?: string,"id"?: string,"is_active"?: boolean,"is_default"?: boolean,"name"?: string,"sort_order"?: number,"type"?: Database["public"]['Enums']["account_type"],"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "money_accounts_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"money_movements": {
                  Row: {
                    "amount_minor": number,"business_date": string,"business_id": string,"created_at": string,"id": string,"money_account_id": string,"occurred_at": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_date": string,"business_id": string,"created_at"?: string,"id"?: string,"money_account_id": string,"occurred_at": string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_date"?: string,"business_id"?: string,"created_at"?: string,"id"?: string,"money_account_id"?: string,"occurred_at"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "money_movements_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "money_movements_money_account_id_fkey"
      columns: ["money_account_id"]
isOneToOne: false
      referencedRelation: "money_accounts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "money_movements_money_account_id_fkey"
      columns: ["money_account_id"]
isOneToOne: false
      referencedRelation: "v_account_balances"
      referencedColumns: ["money_account_id"]
    },{
      foreignKeyName: "money_movements_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"payable_allocations": {
                  Row: {
                    "amount_minor": number,"business_id": string,"created_at": string,"id": string,"payable_id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"created_at"?: string,"id"?: string,"payable_id": string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"created_at"?: string,"id"?: string,"payable_id"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "payable_allocations_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payable_allocations_payable_id_fkey"
      columns: ["payable_id"]
isOneToOne: false
      referencedRelation: "payables"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payable_allocations_payable_id_fkey"
      columns: ["payable_id"]
isOneToOne: false
      referencedRelation: "v_payables"
      referencedColumns: ["payable_id"]
    },{
      foreignKeyName: "payable_allocations_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"payables": {
                  Row: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at": string,"id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at"?: string,"id"?: string,"transaction_id": string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"contact_id"?: string,"created_at"?: string,"id"?: string,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "payables_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payables_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payables_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"platform_admins": {
                  Row: {
                    "added_by": string | null,"created_at": string,"is_super": boolean,"note": string | null,"rights": (string)[],"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "added_by"?: string | null,"created_at"?: string,"is_super"?: boolean,"note"?: string | null,"rights"?: (string)[],"user_id": string
                  }
                  Update: {
                    "added_by"?: string | null,"created_at"?: string,"is_super"?: boolean,"note"?: string | null,"rights"?: (string)[],"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"platform_integrations": {
                  Row: {
                    "api_key": string | null,"enabled": boolean,"provider": string,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "api_key"?: string | null,"enabled"?: boolean,"provider": string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "api_key"?: string | null,"enabled"?: boolean,"provider"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"profiles": {
                  Row: {
                    "created_at": string,"display_name": string | null,"id": string,"locale": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"display_name"?: string | null,"id": string,"locale"?: string,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"display_name"?: string | null,"id"?: string,"locale"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    
                  ]
                },"receivables": {
                  Row: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at": string,"due_date": string | null,"id": string,"status": string,"transaction_id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at"?: string,"due_date"?: string | null,"id"?: string,"status"?: string,"transaction_id": string,"updated_at"?: string
                  }
                  Update: {
                    "amount_minor"?: number,"business_id"?: string,"contact_id"?: string,"created_at"?: string,"due_date"?: string | null,"id"?: string,"status"?: string,"transaction_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "receivables_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "receivables_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "receivables_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"reserved_usernames": {
                  Row: {
                    "name": string
                  }
                  ComputedFields: never
                  Insert: {
                    "name": string
                  }
                  Update: {
                    "name"?: string
                  }
                  Relationships: [
                    
                  ]
                },"sale_discounts": {
                  Row: {
                    "business_id": string,"created_at": string,"discount_minor": number,"percent": number | null,"subtotal_minor": number,"transaction_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"discount_minor": number,"percent"?: number | null,"subtotal_minor": number,"transaction_id": string
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"discount_minor"?: number,"percent"?: number | null,"subtotal_minor"?: number,"transaction_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "sale_discounts_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "sale_discounts_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"sale_lines": {
                  Row: {
                    "business_id": string,"created_at": string,"id": string,"line_minor": number,"name": string,"position": number,"quantity": number,"stock_item_id": string | null,"transaction_id": string,"unit_price_minor": number
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"id"?: string,"line_minor": number,"name": string,"position": number,"quantity": number,"stock_item_id"?: string | null,"transaction_id": string,"unit_price_minor": number
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"id"?: string,"line_minor"?: number,"name"?: string,"position"?: number,"quantity"?: number,"stock_item_id"?: string | null,"transaction_id"?: string,"unit_price_minor"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "sale_lines_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "sale_lines_stock_item_id_fkey"
      columns: ["stock_item_id"]
isOneToOne: false
      referencedRelation: "stock_items"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "sale_lines_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"shop_people": {
                  Row: {
                    "business_id": string,"created_at": string,"device_name": string,"id": string,"name": string,"role": Database["public"]['Enums']["business_role"]
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"device_name": string,"id"?: string,"name": string,"role"?: Database["public"]['Enums']["business_role"]
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"device_name"?: string,"id"?: string,"name"?: string,"role"?: Database["public"]['Enums']["business_role"]
                  }
                  Relationships: [
                    {
      foreignKeyName: "shop_people_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"shop_referrals": {
                  Row: {
                    "account_manager_id": string | null,"assigned_at": string,"assigned_by": string | null,"business_id": string,"heard_from": string | null,"percent": number | null,"source": string
                  }
                  ComputedFields: never
                  Insert: {
                    "account_manager_id"?: string | null,"assigned_at"?: string,"assigned_by"?: string | null,"business_id": string,"heard_from"?: string | null,"percent"?: number | null,"source": string
                  }
                  Update: {
                    "account_manager_id"?: string | null,"assigned_at"?: string,"assigned_by"?: string | null,"business_id"?: string,"heard_from"?: string | null,"percent"?: number | null,"source"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "shop_referrals_account_manager_id_fkey"
      columns: ["account_manager_id"]
isOneToOne: false
      referencedRelation: "account_managers"
      referencedColumns: ["user_id"]
    },{
      foreignKeyName: "shop_referrals_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"sms_messages": {
                  Row: {
                    "body": string | null,"business_id": string,"client_operation_id": string,"contact_id": string | null,"created_at": string,"finished_at": string | null,"id": string,"month": string,"phone": string,"provider": string | null,"provider_ref": string | null,"sent_by": string | null,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "body"?: string | null,"business_id": string,"client_operation_id": string,"contact_id"?: string | null,"created_at"?: string,"finished_at"?: string | null,"id"?: string,"month": string,"phone": string,"provider"?: string | null,"provider_ref"?: string | null,"sent_by"?: string | null,"status"?: string
                  }
                  Update: {
                    "body"?: string | null,"business_id"?: string,"client_operation_id"?: string,"contact_id"?: string | null,"created_at"?: string,"finished_at"?: string | null,"id"?: string,"month"?: string,"phone"?: string,"provider"?: string | null,"provider_ref"?: string | null,"sent_by"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "sms_messages_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "sms_messages_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    }
                  ]
                },"stock_batches": {
                  Row: {
                    "batch_no": string,"business_id": string,"created_at": string,"created_by": string | null,"expiry_date": string | null,"id": string,"is_active": boolean,"item_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "batch_no": string,"business_id": string,"created_at"?: string,"created_by"?: string | null,"expiry_date"?: string | null,"id"?: string,"is_active"?: boolean,"item_id": string
                  }
                  Update: {
                    "batch_no"?: string,"business_id"?: string,"created_at"?: string,"created_by"?: string | null,"expiry_date"?: string | null,"id"?: string,"is_active"?: boolean,"item_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "stock_batches_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "stock_batches_item_id_fkey"
      columns: ["item_id"]
isOneToOne: false
      referencedRelation: "stock_items"
      referencedColumns: ["id"]
    }
                  ]
                },"stock_items": {
                  Row: {
                    "business_id": string,"cost_minor": number | null,"created_at": string,"created_by": string | null,"generic_name": string | null,"id": string,"is_active": boolean,"low_at": number,"name": string,"pack_size": number,"price_minor": number | null,"unit_label": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"cost_minor"?: number | null,"created_at"?: string,"created_by"?: string | null,"generic_name"?: string | null,"id"?: string,"is_active"?: boolean,"low_at"?: number,"name": string,"pack_size"?: number,"price_minor"?: number | null,"unit_label"?: string,"updated_at"?: string
                  }
                  Update: {
                    "business_id"?: string,"cost_minor"?: number | null,"created_at"?: string,"created_by"?: string | null,"generic_name"?: string | null,"id"?: string,"is_active"?: boolean,"low_at"?: number,"name"?: string,"pack_size"?: number,"price_minor"?: number | null,"unit_label"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "stock_items_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"stock_movements": {
                  Row: {
                    "batch_id": string | null,"business_id": string,"created_at": string,"created_by": string | null,"id": string,"item_id": string,"kind": string,"quantity": number,"transaction_id": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "batch_id"?: string | null,"business_id": string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"item_id": string,"kind": string,"quantity": number,"transaction_id"?: string | null
                  }
                  Update: {
                    "batch_id"?: string | null,"business_id"?: string,"created_at"?: string,"created_by"?: string | null,"id"?: string,"item_id"?: string,"kind"?: string,"quantity"?: number,"transaction_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "stock_movements_batch_id_fkey"
      columns: ["batch_id"]
isOneToOne: false
      referencedRelation: "stock_batches"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "stock_movements_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "stock_movements_item_id_fkey"
      columns: ["item_id"]
isOneToOne: false
      referencedRelation: "stock_items"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "stock_movements_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"support_grants": {
                  Row: {
                    "business_id": string,"created_at": string,"expires_at": string,"granted_by": string,"id": string,"reason": string | null,"revoked_at": string | null,"revoked_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"created_at"?: string,"expires_at": string,"granted_by": string,"id"?: string,"reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"created_at"?: string,"expires_at"?: string,"granted_by"?: string,"id"?: string,"reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "support_grants_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"support_sessions": {
                  Row: {
                    "admin_id": string,"business_id": string,"can_edit": boolean,"expires_at": string,"opened_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "admin_id": string,"business_id": string,"can_edit"?: boolean,"expires_at": string,"opened_at"?: string
                  }
                  Update: {
                    "admin_id"?: string,"business_id"?: string,"can_edit"?: boolean,"expires_at"?: string,"opened_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "support_sessions_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"sync_operations": {
                  Row: {
                    "actor_id": string | null,"business_id": string | null,"client_operation_id": string,"created_at": string,"id": string,"kind": string,"result": Json | null,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "actor_id"?: string | null,"business_id"?: string | null,"client_operation_id": string,"created_at"?: string,"id"?: string,"kind": string,"result"?: Json | null,"status"?: string
                  }
                  Update: {
                    "actor_id"?: string | null,"business_id"?: string | null,"client_operation_id"?: string,"created_at"?: string,"id"?: string,"kind"?: string,"result"?: Json | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "sync_operations_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"tax_settings": {
                  Row: {
                    "business_id": string,"rate_percent": number,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "business_id": string,"rate_percent": number,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "business_id"?: string,"rate_percent"?: number,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "tax_settings_business_id_fkey"
      columns: ["business_id"]
isOneToOne: true
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"transactions": {
                  Row: {
                    "amount_minor": number,"business_date": string,"business_id": string,"category_id": string | null,"charge_for_id": string | null,"client_operation_id": string,"contact_id": string | null,"created_at": string,"created_by": string,"currency_code": string,"description": string | null,"id": string,"kind": Database["public"]['Enums']["transaction_kind"],"note": string | null,"occurred_at": string,"prescription_ref": string | null,"reference": string | null,"reversed_by_transaction_id": string | null,"reverses_transaction_id": string | null,"status": Database["public"]['Enums']["transaction_status"],"updated_at": string,"cancels_same_day": boolean | null
                  }
                  ComputedFields: "cancels_same_day"
                  Insert: {
                    "amount_minor": number,"business_date": string,"business_id": string,"category_id"?: string | null,"charge_for_id"?: string | null,"client_operation_id": string,"contact_id"?: string | null,"created_at"?: string,"created_by": string,"currency_code": string,"description"?: string | null,"id"?: string,"kind": Database["public"]['Enums']["transaction_kind"],"note"?: string | null,"occurred_at": string,"prescription_ref"?: string | null,"reference"?: string | null,"reversed_by_transaction_id"?: string | null,"reverses_transaction_id"?: string | null,"status"?: Database["public"]['Enums']["transaction_status"],"updated_at"?: string
                  }
                  Update: {
                    "amount_minor"?: number,"business_date"?: string,"business_id"?: string,"category_id"?: string | null,"charge_for_id"?: string | null,"client_operation_id"?: string,"contact_id"?: string | null,"created_at"?: string,"created_by"?: string,"currency_code"?: string,"description"?: string | null,"id"?: string,"kind"?: Database["public"]['Enums']["transaction_kind"],"note"?: string | null,"occurred_at"?: string,"prescription_ref"?: string | null,"reference"?: string | null,"reversed_by_transaction_id"?: string | null,"reverses_transaction_id"?: string | null,"status"?: Database["public"]['Enums']["transaction_status"],"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "transactions_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_category_id_fkey"
      columns: ["category_id"]
isOneToOne: false
      referencedRelation: "categories"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_charge_for_id_fkey"
      columns: ["charge_for_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_reversed_by_transaction_id_fkey"
      columns: ["reversed_by_transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "transactions_reverses_transaction_id_fkey"
      columns: ["reverses_transaction_id"]
isOneToOne: false
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"username_sign_in_failures": {
                  Row: {
                    "failed_at": string,"id": number,"key": string,"scope": string
                  }
                  ComputedFields: never
                  Insert: {
                    "failed_at"?: string,"id"?: never,"key": string,"scope": string
                  }
                  Update: {
                    "failed_at"?: string,"id"?: never,"key"?: string,"scope"?: string
                  }
                  Relationships: [
                    
                  ]
                },"usernames": {
                  Row: {
                    "created_at": string,"user_id": string,"username": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"user_id": string,"username": string
                  }
                  Update: {
                    "created_at"?: string,"user_id"?: string,"username"?: string
                  }
                  Relationships: [
                    
                  ]
                }
          }
          Views: {
            "v_account_balances": {
                  Row: {
                    "balance_minor": number | null,"business_id": string,"currency_code": string,"is_active": boolean,"is_default": boolean,"money_account_id": string,"name": string,"sort_order": number,"type": Database["public"]['Enums']["account_type"]
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "money_accounts_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    }
                  ]
                },"v_customer_balances": {
                  Row: {
                    "business_id": string,"contact_id": string,"outstanding_minor": number | null
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "receivables_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "receivables_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    }
                  ]
                },"v_customer_deposits": {
                  Row: {
                    "business_id": string,"contact_id": string,"deposit_minor": number | null
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "customer_deposits_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "customer_deposits_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    }
                  ]
                },"v_loan_balances": {
                  Row: {
                    "business_id": string,"created_at": string,"currency_code": string,"lender_name": string,"loan_id": string,"note": string | null,"outstanding_minor": number | null,"principal_minor": number,"repaid_minor": number | null,"taken_on": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "loans_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "loans_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                },"v_payables": {
                  Row: {
                    "amount_minor": number,"business_id": string,"contact_id": string,"created_at": string,"outstanding_minor": number | null,"payable_id": string,"transaction_id": string
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "payables_business_id_fkey"
      columns: ["business_id"]
isOneToOne: false
      referencedRelation: "businesses"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payables_contact_id_fkey"
      columns: ["contact_id"]
isOneToOne: false
      referencedRelation: "contacts"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payables_transaction_id_fkey"
      columns: ["transaction_id"]
isOneToOne: true
      referencedRelation: "transactions"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Functions: {
            "admin_own_shops_only":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"admin_sees_shop":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"admin_shop_activity":
{ Args: { "p_last_entry": string }; Returns: string
                           },
"apply_customer_deposit":
{ Args: { "p_business_id": string,"p_contact_id": string }; Returns: number
                           },
"assert_account_manager":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"assert_admin_sees_all":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"assert_admin_sees_shop":
{ Args: { "p_business_id": string }; Returns: undefined
                           },
"assert_feature":
{ Args: { "p_business_id": string,"p_feature": string }; Returns: undefined
                           },
"assert_member":
{ Args: { "p_business_id": string,"p_roles"?: (Database["public"]['Enums']["business_role"])[] }; Returns: undefined
                           },
"assert_platform_admin":
{ Args: { "p_right"?: string }; Returns: undefined
                           },
"assert_super_admin":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"audit":
{ Args: { "p_action": string,"p_business_id": string,"p_data"?: Json,"p_entity_id": string,"p_entity_type": string }; Returns: undefined
                           },
"billing_apply_payment":
{ Args: { "p_amount_minor": number,"p_channel"?: string,"p_currency_code": string,"p_paid_at"?: string,"p_reference": string }; Returns: Json
                           },
"billing_event_processed":
{ Args: { "p_event_key": string }; Returns: undefined
                           },
"billing_find_discount":
{ Args: { "p_code": string }; Returns: {
              "active": boolean,
"code": string,
"created_at": string,
"created_by": string | null,
"id": string,
"max_uses": number | null,
"note": string | null,
"percent_off": number,
"valid_until": string | null
            }
                          SetofOptions: {
        from: "*"
        to: "discount_codes"
        isOneToOne: true
        isSetofReturn: false
      } },
"billing_grace":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"billing_mark_paid":
{ Args: { "p_channel": string,"p_paid_at": string,"p_payment_id": string }; Returns: Json
                           },
"billing_payments_on":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           } |
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"billing_record_event":
{ Args: { "p_event_key": string,"p_event_type": string,"p_payload": Json,"p_reference": string }; Returns: boolean
                           },
"business_local_date":
{ Args: { "p_business_id": string,"p_occurred_at": string }; Returns: string
                           },
"business_statement":
{ Args: { "p_business_id": string,"p_months": number }; Returns: Json
                           },
"cancels_same_day":
{ Args: { "p_tx": Omit<Database["public"]['Tables']["transactions"]['Row'], Database["public"]['Tables']["transactions"]['ComputedFields']> }; Returns: boolean
                           },
"change_kind_group":
{ Args: { "p_kind": Database["public"]['Enums']["transaction_kind"] }; Returns: string
                           },
"check_expense_lines":
{ Args: { "p_amount_minor": number,"p_description": string,"p_lines": Json }; Returns: string
                           },
"clean_text":
{ Args: { "p_text": string }; Returns: string
                           },
"commission_percent_ok":
{ Args: { "p_percent": number }; Returns: boolean
                           },
"create_business_core":
{ Args: { "p_business_type": string,"p_client_operation_id": string,"p_country_code": string,"p_currency_code": string,"p_name": string,"p_timezone": string }; Returns: Json
                           },
"currency_minor_unit":
{ Args: { "p_currency_code": string }; Returns: number
                           },
"document_branding":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"document_discount":
{ Args: { "p_transaction_id": string }; Returns: Json
                           },
"document_lines":
{ Args: { "p_transaction_id": string }; Returns: Json
                           },
"document_pay_to":
{ Args: { "p_business_id": string,"p_kind": string }; Returns: Json
                           },
"document_payload":
{ Args: { "p_id": string }; Returns: Json
                           },
"early_features":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"feature_switched_on":
{ Args: { "p_business_id": string,"p_feature": string }; Returns: boolean
                           },
"free_plus":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"has_admin_right":
{ Args: { "p_right": string }; Returns: boolean
                           },
"has_feature":
{ Args: { "p_business_id": string,"p_feature": string }; Returns: boolean
                           },
"has_plus":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"has_support_access":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"has_support_edit":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"integration_secret":
{ Args: { "p_provider": string }; Returns: Json
                           },
"is_account_manager":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"is_member":
{ Args: { "p_business_id": string,"p_roles"?: (Database["public"]['Enums']["business_role"])[] }; Returns: boolean
                           },
"is_platform_admin":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"may_add_shop":
{ Args: { "p_user_id": string }; Returns: boolean
                           },
"may_change_entry":
{ Args: { "p_business_date": string,"p_business_id": string,"p_created_by": string }; Returns: boolean
                           },
"new_referral_code":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"new_share_token":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"normalise_referral_code":
{ Args: { "p_code": string }; Returns: string
                           },
"open_debts":
{ Args: { "p_business_id": string,"p_contact_id"?: string }; Returns: {
              "amount_minor": number,"business_date": string,"contact_id": string,"description": string,"left_minor": number
            }[]
                           },
"papers_business_id":
{ Args: { "p_name": string }; Returns: string
                           },
"pay_details_json":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"person_label":
{ Args: { "p_user_id": string }; Returns: string
                           },
"plus_switch":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"post_money_event":
{ Args: { "p_amount_minor": number,"p_audit_action": string,"p_business_date": string,"p_business_id": string,"p_category_id": string,"p_category_kind": Database["public"]['Enums']["category_kind"],"p_client_operation_id": string,"p_description": string,"p_kind": Database["public"]['Enums']["transaction_kind"],"p_money_account_id": string,"p_movement_sign": number,"p_note": string,"p_occurred_at": string,"p_sync_kind": string }; Returns: Json
                           },
"public_get_business_statement":
{ Args: { "p_token": string }; Returns: Json
                           },
"public_get_customer_statement":
{ Args: { "p_token": string }; Returns: Json
                           },
"public_get_shared_document":
{ Args: { "p_token": string }; Returns: Json
                           },
"public_referral_inviter":
{ Args: { "p_code": string }; Returns: Json
                           },
"record_charge":
{ Args: { "p_business_id": string,"p_charge_minor": number,"p_client_operation_id": string,"p_parent_id": string }; Returns: undefined
                           },
"record_commission":
{ Args: { "p_payment_id": string }; Returns: undefined
                           },
"referral_earns_until":
{ Args: { "p_assigned_at": string }; Returns: string
                           },
"rpc_add_shop_person":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_device_name": string,"p_name": string,"p_role": string }; Returns: Json
                           },
"rpc_adjust_count":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_count_id": string,"p_reason": string }; Returns: Json
                           },
"rpc_admin_assign_shop":
{ Args: { "p_account_manager_id": string,"p_business_id": string,"p_percent"?: number,"p_reason": string }; Returns: Json
                           },
"rpc_admin_billing_settings":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_business_features":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_admin_cancel_commission":
{ Args: { "p_id": string,"p_reason": string }; Returns: Json
                           },
"rpc_admin_close_business":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_admin_create_discount_code":
{ Args: { "p_code": string,"p_max_uses"?: number,"p_note"?: string,"p_percent_off": number,"p_valid_days"?: number }; Returns: Json
                           },
"rpc_admin_dashboard":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_usage_summary":
{ Args: { "p_days"?: number }; Returns: Json
                           },
"rpc_admin_delete_account":
{ Args: { "p_client_operation_id"?: string,"p_email": string,"p_reason": string,"p_user_id": string }; Returns: Json
                           },
"rpc_admin_delete_shop":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_name": string,"p_reason": string }; Returns: Json
                           },
"rpc_admin_delete_shops":
{ Args: { "p_business_ids": (string)[],"p_client_operation_id": string,"p_count": number,"p_reason": string }; Returns: Json
                           },
"rpc_admin_duplicate_shops":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_account_managers":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_accounts":
{ Args: { "p_before"?: string,"p_limit"?: number,"p_search"?: string }; Returns: Json
                           },
"rpc_admin_list_admins":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_businesses":
{ Args: { "p_before"?: string,"p_limit"?: number,"p_search"?: string }; Returns: Json
                           },
"rpc_admin_list_discount_codes":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_integrations":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_payouts":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_list_unassigned_shops":
{ Args: { "p_before"?: string,"p_limit"?: number }; Returns: Json
                           },
"rpc_admin_mark_commissions_paid":
{ Args: { "p_ids": (string)[],"p_reference": string }; Returns: Json
                           },
"rpc_admin_open_business":
{ Args: { "p_business_id": string,"p_edit"?: boolean }; Returns: Json
                           },
"rpc_admin_overview":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_admin_remove_admin":
{ Args: { "p_user_id": string }; Returns: Json
                           },
"rpc_admin_save_account_manager":
{ Args: { "p_code"?: string,"p_email": string,"p_note"?: string,"p_percent"?: number }; Returns: Json
                           },
"rpc_admin_save_admin":
{ Args: { "p_email": string,"p_is_super"?: boolean,"p_note"?: string,"p_rights": (string)[] }; Returns: Json
                           },
"rpc_admin_save_commission_settings":
{ Args: { "p_default_percent": number,"p_hold_days": number,"p_min_payout_minor": number }; Returns: Json
                           } |
{ Args: { "p_default_percent": number,"p_earning_months": number,"p_hold_days": number,"p_min_payout_minor": number }; Returns: Json
                           },
"rpc_admin_search_accounts":
{ Args: { "p_before"?: string,"p_filter"?: string,"p_limit"?: number,"p_search"?: string }; Returns: Json
                           },
"rpc_admin_search_businesses":
{ Args: { "p_activity"?: string,"p_before"?: string,"p_kind"?: string,"p_limit"?: number,"p_plan"?: string,"p_search"?: string,"p_status"?: string }; Returns: Json
                           },
"rpc_admin_set_account_manager_active":
{ Args: { "p_active": boolean,"p_user_id": string }; Returns: Json
                           },
"rpc_admin_set_business_feature":
{ Args: { "p_business_id": string,"p_feature": string,"p_on": boolean }; Returns: Json
                           },
"rpc_admin_set_business_payments":
{ Args: { "p_business_id": string,"p_mode": string }; Returns: Json
                           },
"rpc_admin_set_business_plus":
{ Args: { "p_business_id": string,"p_mode": string,"p_reason"?: string }; Returns: Json
                           },
"rpc_admin_set_business_status":
{ Args: { "p_business_id": string,"p_reason": string,"p_status": string }; Returns: Json
                           },
"rpc_admin_set_business_type":
{ Args: { "p_business_id": string,"p_business_type": string,"p_client_operation_id": string,"p_reason": string }; Returns: Json
                           },
"rpc_admin_set_discount_code_active":
{ Args: { "p_active": boolean,"p_id": string }; Returns: Json
                           },
"rpc_admin_set_integration":
{ Args: { "p_api_key"?: string,"p_clear_key"?: boolean,"p_enabled": boolean,"p_provider": string }; Returns: Json
                           },
"rpc_admin_set_payments_on":
{ Args: { "p_on": boolean }; Returns: Json
                           },
"rpc_admin_set_shop_commission":
{ Args: { "p_business_id": string,"p_percent": number }; Returns: Json
                           },
"rpc_admin_shop_referral":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_admin_shop_sms":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_admin_update_billing_product":
{ Args: { "p_active": boolean,"p_amount_minor": number,"p_code": string }; Returns: Json
                           },
"rpc_admin_whoami":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_billing_start_payment":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_discount_code"?: string,"p_product_code": string }; Returns: Json
                           },
"rpc_billing_status":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_business_statement":
{ Args: { "p_business_id": string,"p_months"?: number }; Returns: Json
                           },
"rpc_change_membership":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_membership_id": string,"p_role"?: string,"p_status"?: string }; Returns: Json
                           },
"rpc_check_discount_code":
{ Args: { "p_business_id": string,"p_code": string }; Returns: Json
                           },
"rpc_close_books":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_through": string }; Returns: Json
                           },
"rpc_close_day":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_counted_minor": number,"p_money_account_id": string,"p_note"?: string }; Returns: Json
                           },
"rpc_collect_list":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_correct_entry":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_entry": Json,"p_reason": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_correct_sale":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_category_id"?: string,"p_client_operation_id": string,"p_contact_id"?: string,"p_description"?: string,"p_discount_minor"?: number,"p_discount_percent"?: number,"p_lines"?: Json,"p_money_account_id"?: string,"p_note"?: string,"p_occurred_at": string,"p_prescription_ref"?: string,"p_reason": string,"p_received_minor": number,"p_transaction_id": string }; Returns: Json
                           },
"rpc_create_attachment":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_mime_type": string,"p_size_bytes": number,"p_transaction_id"?: string }; Returns: Json
                           },
"rpc_create_business_and_owner":
{ Args: { "p_business_type": string,"p_client_operation_id": string,"p_country_code": string,"p_currency_code": string,"p_heard_from"?: string,"p_name": string,"p_referral_code"?: string,"p_referral_source"?: string,"p_timezone": string }; Returns: Json
                           },
"rpc_create_sale":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_category_id"?: string,"p_client_operation_id": string,"p_contact_id"?: string,"p_description"?: string,"p_money_account_id"?: string,"p_note"?: string,"p_occurred_at": string,"p_received_minor": number }; Returns: Json
                           },
"rpc_create_sale_with_items":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_category_id"?: string,"p_client_operation_id": string,"p_contact_id"?: string,"p_description"?: string,"p_discount_minor"?: number,"p_discount_percent"?: number,"p_items"?: Json,"p_lines"?: Json,"p_money_account_id"?: string,"p_note"?: string,"p_occurred_at": string,"p_prescription_ref"?: string,"p_received_minor": number }; Returns: Json
                           },
"rpc_day_summary":
{ Args: { "p_business_id": string,"p_date"?: string }; Returns: Json
                           },
"rpc_daybook_days":
{ Args: { "p_business_id": string,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_email_confirmation":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_expense_lines":
{ Args: { "p_business_id": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_export_business_data":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_get_branding":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_get_customer_statement":
{ Args: { "p_business_id": string,"p_contact_id": string,"p_from"?: string,"p_to"?: string }; Returns: Json
                           },
"rpc_get_customer_statement_share":
{ Args: { "p_business_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_get_dashboard_summary":
{ Args: { "p_business_id": string,"p_from"?: string,"p_to"?: string }; Returns: Json
                           },
"rpc_get_document":
{ Args: { "p_business_id": string,"p_document_id": string }; Returns: Json
                           },
"rpc_get_document_share":
{ Args: { "p_business_id": string,"p_document_id": string }; Returns: Json
                           },
"rpc_get_entry_for_change":
{ Args: { "p_business_id": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_get_loan":
{ Args: { "p_business_id": string,"p_loan_id": string }; Returns: Json
                           },
"rpc_get_pay_details":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_get_sale_for_change":
{ Args: { "p_business_id": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_get_supplier":
{ Args: { "p_business_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_invite_member":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_email": string,"p_role": string }; Returns: Json
                           },
"rpc_issue_document":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id"?: string | null,"p_kind": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_link_attachment":
{ Args: { "p_attachment_id": string,"p_business_id": string,"p_client_operation_id": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_list_attachments":
{ Args: { "p_business_id": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_list_documents":
{ Args: { "p_business_id": string,"p_cursor"?: Json,"p_filter"?: string,"p_kind": string,"p_limit"?: number,"p_search"?: string }; Returns: Json
                           },
"rpc_list_loans":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_list_shop_people":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_list_suppliers":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_list_support_access":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_log_reminder":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_my_account_manager":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_my_commissions":
{ Args: { "p_before"?: string,"p_limit"?: number }; Returns: Json
                           },
"rpc_my_features":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_my_referred_shops":
{ Args: { "p_limit"?: number }; Returns: Json
                           },
"rpc_my_shops_summary":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_my_username":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"rpc_pay_supplier":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_contact_id": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_pharmacy_dashboard":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_possible_double_expense":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_description": string }; Returns: Json
                           },
"rpc_receive_pharmacy_batch":
{ Args: { "p_batch_no": string,"p_business_id": string,"p_client_operation_id": string,"p_expiry_date": string,"p_extra_units"?: number,"p_item_id": string,"p_packs": number }; Returns: Json
                           },
"rpc_recent_customers":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_recent_expense_descriptions":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_record_collection":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_contact_id": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_record_deposit":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_contact_id": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_record_expense":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_category_id": string,"p_client_operation_id": string,"p_description"?: string,"p_lines"?: Json,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string,"p_supplier_id"?: string | null }; Returns: Json
                           },
"rpc_record_loan":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_lender_name": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_record_loan_repayment":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_interest_minor": number,"p_loan_id": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_record_opening_balance":
{ Args: { "p_amount_minor": number,"p_as_of": string,"p_business_id": string,"p_client_operation_id": string,"p_money_account_id": string }; Returns: Json
                           },
"rpc_record_owner_movement":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_direction": string,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string }; Returns: Json
                           },
"rpc_record_spend_on_credit":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_entry": Json,"p_kind": string }; Returns: Json
                           },
"rpc_record_stock_purchase":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_category_id": string,"p_client_operation_id": string,"p_description"?: string,"p_lines"?: Json,"p_money_account_id": string,"p_note"?: string,"p_occurred_at": string,"p_supplier_id"?: string | null }; Returns: Json
                           },
"rpc_record_with_charge":
{ Args: { "p_business_id": string,"p_charge_minor": number,"p_client_operation_id": string,"p_entry": Json,"p_kind": string }; Returns: Json
                           },
"rpc_remove_stock_item":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_item_id": string }; Returns: Json
                           },
"rpc_report_account_statement":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_cash_movement":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_customer_debts":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_expenses":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_money_received":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_sales":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_report_stock_purchases":
{ Args: { "p_business_id": string,"p_filters"?: Json,"p_from": string,"p_to": string }; Returns: Json
                           },
"rpc_reverse_transaction":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_reason": string,"p_transaction_id": string }; Returns: Json
                           },
"rpc_sale_suggestions":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_save_branding":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_colour": string,"p_hide_footer": boolean,"p_logo": string }; Returns: Json
                           },
"rpc_save_collect_settings":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_momo_name": string,"p_momo_number": string,"p_remind_every_days": number }; Returns: Json
                           },
"rpc_save_pharmacy_item":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_generic_name": string,"p_item_id": string,"p_low_at": number,"p_name": string,"p_pack_size": number,"p_unit_label": string }; Returns: Json
                           },
"rpc_save_stock_item":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_item_id": string,"p_low_at": number,"p_name": string,"p_quantity"?: number }; Returns: Json
                           },
"rpc_save_tax_rate":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_rate_percent": number }; Returns: Json
                           },
"rpc_set_business_phone":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_phone": string }; Returns: Json
                           },
"rpc_set_pay_details":
{ Args: { "p_account_name": string,"p_account_number": string,"p_bank_branch": string,"p_bank_name": string,"p_business_id": string,"p_client_operation_id": string,"p_momo_name": string,"p_momo_number": string }; Returns: Json
                           },
"rpc_set_payment_method":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_enabled": boolean,"p_method": string }; Returns: Json
                           },
"rpc_set_stock_price":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_item_id": string,"p_price_minor": number }; Returns: Json
                           },
"rpc_set_username":
{ Args: { "p_client_operation_id": string,"p_username": string }; Returns: Json
                           },
"rpc_share_business_statement":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_months": number }; Returns: Json
                           },
"rpc_share_customer_statement":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_share_document":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_document_id": string }; Returns: Json
                           },
"rpc_shop_allowance":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"rpc_sms_allowance":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_sms_reserve":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_start_trial":
{ Args: { "p_business_id": string,"p_client_operation_id": string }; Returns: Json
                           },
"rpc_stock_list":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_stock_move":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_item_id": string,"p_kind": string,"p_quantity": number }; Returns: Json
                           },
"rpc_stop_business_statement":
{ Args: { "p_business_id": string,"p_client_operation_id": string }; Returns: Json
                           },
"rpc_stop_customer_statement":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_stop_sharing_document":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_document_id": string }; Returns: Json
                           },
"rpc_tax_summary":
{ Args: { "p_business_id": string,"p_year"?: number }; Returns: Json
                           },
"rpc_transfer_between_accounts":
{ Args: { "p_amount_minor": number,"p_business_id": string,"p_client_operation_id": string,"p_from_account_id": string,"p_note"?: string,"p_occurred_at": string,"p_to_account_id": string }; Returns: Json
                           },
"rpc_update_business_name":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_name": string }; Returns: Json
                           },
"rpc_use_deposit":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_contact_id": string }; Returns: Json
                           },
"rpc_week_summary":
{ Args: { "p_business_id": string }; Returns: Json
                           },
"rpc_write_off_expired":
{ Args: { "p_batch_id": string,"p_business_id": string,"p_client_operation_id": string }; Returns: Json
                           },
"sale_paid_later":
{ Args: { "p_transaction_id": string }; Returns: number
                           },
"save_expense_lines":
{ Args: { "p_business_id": string,"p_kind": Database["public"]['Enums']["transaction_kind"],"p_lines": Json,"p_transaction_id": string }; Returns: undefined
                           },
"shop_has_plus":
{ Args: { "p_business_id": string }; Returns: boolean
                           },
"shop_today":
{ Args: { "p_business_id": string }; Returns: string
                           },
"sms_finish":
{ Args: { "p_body": string,"p_id": string,"p_provider": string,"p_ref": string,"p_status": string }; Returns: Json
                           },
"sms_ghana_number":
{ Args: { "p_phone": string }; Returns: string
                           },
"sms_monthly_limit":
{ Args: Record<PropertyKey, never>; Returns: number
                           },
"sms_used":
{ Args: { "p_business_id": string }; Returns: number
                           },
"sync_record":
{ Args: { "p_business_id": string,"p_client_operation_id": string,"p_kind": string,"p_result": Json }; Returns: Json
                           },
"sync_replay":
{ Args: { "p_client_operation_id": string }; Returns: Json
                           },
"username_find":
{ Args: { "p_username": string }; Returns: string
                           },
"username_sign_in_gate":
{ Args: { "p_connection_key": string,"p_username": string }; Returns: Json
                           },
"username_sign_in_ok":
{ Args: { "p_attempt": number,"p_connection": number }; Returns: undefined
                           }
          }
          Enums: {
            "account_type": "cash"|"mobile_money"|"bank"|"other"|"cheque","business_role": "owner"|"manager"|"staff"|"viewer","category_kind": "sale"|"operating_expense"|"stock_purchase","membership_status": "active"|"invited"|"removed","transaction_kind": "sale"|"collection"|"expense"|"stock_purchase"|"transfer"|"owner_contribution"|"owner_withdrawal"|"opening_balance"|"reversal"|"loan_received"|"loan_repayment"|"deposit_received"|"deposit_used"|"supplier_payment"|"count_adjustment","transaction_status": "posted"|"reversed"
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "graphql_public": {
          Enums: {
            
          }
        },"public": {
          Enums: {
            "account_type": ["cash", "mobile_money", "bank", "other", "cheque"],"business_role": ["owner", "manager", "staff", "viewer"],"category_kind": ["sale", "operating_expense", "stock_purchase"],"membership_status": ["active", "invited", "removed"],"transaction_kind": ["sale", "collection", "expense", "stock_purchase", "transfer", "owner_contribution", "owner_withdrawal", "opening_balance", "reversal", "loan_received", "loan_repayment", "deposit_received", "deposit_used", "supplier_payment", "count_adjustment"],"transaction_status": ["posted", "reversed"]
          }
        }
} as const
