// GENERATED - do not edit; run scripts/api/codegen.sh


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
            "content_packs": {
                  Row: {
                    "free_window_end": string | null,"free_window_start": string | null,"game": string,"id": string,"product_ids": (string)[] | null,"published": boolean,"sort": number,"tier": string,"title": NonNullable<Json>,"unlock": NonNullable<Json>
                  }
                  ComputedFields: never
                  Insert: {
                    "free_window_end"?: string | null,"free_window_start"?: string | null,"game": string,"id": string,"product_ids"?: (string)[] | null,"published"?: boolean,"sort"?: number,"tier": string,"title": NonNullable<Json>,"unlock": NonNullable<Json>
                  }
                  Update: {
                    "free_window_end"?: string | null,"free_window_start"?: string | null,"game"?: string,"id"?: string,"product_ids"?: (string)[] | null,"published"?: boolean,"sort"?: number,"tier"?: string,"title"?: NonNullable<Json>,"unlock"?: NonNullable<Json>
                  }
                  Relationships: [
                    
                  ]
                },"insight_submissions": {
                  Row: {
                    "bin": string,"metric": string,"nonce": string,"received_on": string,"week": string
                  }
                  ComputedFields: never
                  Insert: {
                    "bin": string,"metric": string,"nonce": string,"received_on"?: string,"week": string
                  }
                  Update: {
                    "bin"?: string,"metric"?: string,"nonce"?: string,"received_on"?: string,"week"?: string
                  }
                  Relationships: [
                    
                  ]
                },"pack_assets": {
                  Row: {
                    "accessibility_label": NonNullable<Json>,"asset_id": string,"pack_id": string,"sha256": string,"size_bytes": number,"storage_path": string,"version": number
                  }
                  ComputedFields: never
                  Insert: {
                    "accessibility_label": NonNullable<Json>,"asset_id": string,"pack_id": string,"sha256": string,"size_bytes": number,"storage_path": string,"version": number
                  }
                  Update: {
                    "accessibility_label"?: NonNullable<Json>,"asset_id"?: string,"pack_id"?: string,"sha256"?: string,"size_bytes"?: number,"storage_path"?: string,"version"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "pack_assets_version_fkey"
      columns: ["pack_id","version"]
isOneToOne: false
      referencedRelation: "pack_versions"
      referencedColumns: ["pack_id","version"]
    }
                  ]
                },"pack_versions": {
                  Row: {
                    "created_at": string,"is_current": boolean,"pack_id": string,"version": number
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"is_current"?: boolean,"pack_id": string,"version": number
                  }
                  Update: {
                    "created_at"?: string,"is_current"?: boolean,"pack_id"?: string,"version"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "pack_versions_pack_id_fkey"
      columns: ["pack_id"]
isOneToOne: false
      referencedRelation: "content_packs"
      referencedColumns: ["id"]
    }
                  ]
                },"parent_feedback": {
                  Row: {
                    "app_version": string | null,"consented": boolean,"feedback_id": string,"feedback_type": string,"message": string,"os_version": string | null,"received_on": string,"title": string
                  }
                  ComputedFields: never
                  Insert: {
                    "app_version"?: string | null,"consented": boolean,"feedback_id": string,"feedback_type": string,"message": string,"os_version"?: string | null,"received_on"?: string,"title": string
                  }
                  Update: {
                    "app_version"?: string | null,"consented"?: boolean,"feedback_id"?: string,"feedback_type"?: string,"message"?: string,"os_version"?: string | null,"received_on"?: string,"title"?: string
                  }
                  Relationships: [
                    
                  ]
                },"remote_config": {
                  Row: {
                    "key": string,"platform": string,"updated_at": string,"value": NonNullable<Json>
                  }
                  ComputedFields: never
                  Insert: {
                    "key": string,"platform": string,"updated_at"?: string,"value": NonNullable<Json>
                  }
                  Update: {
                    "key"?: string,"platform"?: string,"updated_at"?: string,"value"?: NonNullable<Json>
                  }
                  Relationships: [
                    
                  ]
                }
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "insight_band":
{ Args: { "p_bin": string,"p_metric": string,"p_week": string }; Returns: {
              "cohort_size": number,"upper_share": number
            }[]
                           },
"list_published_packs":
{ Args: { "p_game": string }; Returns: {
              "asset_count": number,"current_version": number,"free_window_end": string,"free_window_start": string,"game": string,"id": string,"product_ids": (string)[],"published": boolean,"size_bytes": number,"sort": number,"tier": string,"title": Json,"unlock": Json
            }[]
                           },
"prune_insight_submissions":
{ Args: { "p_cutoff": string,"p_limit"?: number }; Returns: number
                           },
"prune_parent_feedback":
{ Args: { "p_cutoff": string,"p_limit"?: number }; Returns: number
                           }
          }
          Enums: {
            [_ in never]: never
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
            
          }
        }
} as const
