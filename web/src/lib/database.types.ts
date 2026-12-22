
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "public": {
          Tables: {
            "households": {
                  Row: {
                    "id": string,"name": string
                  }
                  ComputedFields: never
                  Insert: {
                    "id"?: string,"name": string
                  }
                  Update: {
                    "id"?: string,"name"?: string
                  }
                  Relationships: [
                    
                  ]
                },"meal_plan": {
                  Row: {
                    "date": string,"dish": string,"household_id": string,"updated_at": string,"updated_by": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "date": string,"dish": string,"household_id"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "date"?: string,"dish"?: string,"household_id"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "meal_plan_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "meal_plan_updated_by_fkey"
      columns: ["updated_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"measurements": {
                  Row: {
                    "humidity": number,"measured_at": string,"pressure": number,"received_at": string,"station_id": string,"temperature": number
                  }
                  ComputedFields: never
                  Insert: {
                    "humidity": number,"measured_at": string,"pressure": number,"received_at"?: string,"station_id": string,"temperature": number
                  }
                  Update: {
                    "humidity"?: number,"measured_at"?: string,"pressure"?: number,"received_at"?: string,"station_id"?: string,"temperature"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "measurements_station_id_fkey"
      columns: ["station_id"]
isOneToOne: false
      referencedRelation: "stations"
      referencedColumns: ["id"]
    }
                  ]
                },"measurements_hourly": {
                  Row: {
                    "hour": string,"humidity_avg": number,"humidity_max": number,"humidity_min": number,"pressure_avg": number,"pressure_max": number,"pressure_min": number,"sample_count": number,"station_id": string,"temperature_avg": number,"temperature_max": number,"temperature_min": number
                  }
                  ComputedFields: never
                  Insert: {
                    "hour": string,"humidity_avg": number,"humidity_max": number,"humidity_min": number,"pressure_avg": number,"pressure_max": number,"pressure_min": number,"sample_count": number,"station_id": string,"temperature_avg": number,"temperature_max": number,"temperature_min": number
                  }
                  Update: {
                    "hour"?: string,"humidity_avg"?: number,"humidity_max"?: number,"humidity_min"?: number,"pressure_avg"?: number,"pressure_max"?: number,"pressure_min"?: number,"sample_count"?: number,"station_id"?: string,"temperature_avg"?: number,"temperature_max"?: number,"temperature_min"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "measurements_hourly_station_id_fkey"
      columns: ["station_id"]
isOneToOne: false
      referencedRelation: "stations"
      referencedColumns: ["id"]
    }
                  ]
                },"notification_settings": {
                  Row: {
                    "ntfy_topic": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "ntfy_topic": string,"user_id"?: string
                  }
                  Update: {
                    "ntfy_topic"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "notification_settings_user_id_fkey"
      columns: ["user_id"]
isOneToOne: true
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"profiles": {
                  Row: {
                    "display_name": string,"household_id": string,"id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "display_name": string,"household_id": string,"id": string
                  }
                  Update: {
                    "display_name"?: string,"household_id"?: string,"id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "profiles_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    }
                  ]
                },"shopping_categories": {
                  Row: {
                    "household_id": string,"id": string,"name": string,"sort_order": number
                  }
                  ComputedFields: never
                  Insert: {
                    "household_id": string,"id"?: string,"name": string,"sort_order": number
                  }
                  Update: {
                    "household_id"?: string,"id"?: string,"name"?: string,"sort_order"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "shopping_categories_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    }
                  ]
                },"shopping_items": {
                  Row: {
                    "category_id": string,"created_at": string,"created_by": string | null,"done_at": string | null,"done_by": string | null,"household_id": string,"id": string,"is_done": boolean,"name": string,"quantity": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "category_id": string,"created_at"?: string,"created_by"?: string | null,"done_at"?: string | null,"done_by"?: string | null,"household_id"?: string,"id"?: string,"is_done"?: boolean,"name": string,"quantity"?: string | null
                  }
                  Update: {
                    "category_id"?: string,"created_at"?: string,"created_by"?: string | null,"done_at"?: string | null,"done_by"?: string | null,"household_id"?: string,"id"?: string,"is_done"?: boolean,"name"?: string,"quantity"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "shopping_items_created_by_fkey"
      columns: ["created_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "shopping_items_done_by_fkey"
      columns: ["done_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "shopping_items_household_id_category_id_fkey"
      columns: ["household_id","category_id"]
isOneToOne: false
      referencedRelation: "shopping_categories"
      referencedColumns: ["household_id","id"]
    },{
      foreignKeyName: "shopping_items_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    }
                  ]
                },"stations": {
                  Row: {
                    "household_id": string,"id": string,"name": string,"sensor_error_at": string | null,"station_user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "household_id": string,"id"?: string,"name": string,"sensor_error_at"?: string | null,"station_user_id": string
                  }
                  Update: {
                    "household_id"?: string,"id"?: string,"name"?: string,"sensor_error_at"?: string | null,"station_user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "stations_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    }
                  ]
                },"todos": {
                  Row: {
                    "assigned_to": string | null,"created_at": string,"created_by": string | null,"done_at": string | null,"done_by": string | null,"due_date": string | null,"household_id": string,"id": string,"is_done": boolean,"notes": string | null,"title": string
                  }
                  ComputedFields: never
                  Insert: {
                    "assigned_to"?: string | null,"created_at"?: string,"created_by"?: string | null,"done_at"?: string | null,"done_by"?: string | null,"due_date"?: string | null,"household_id"?: string,"id"?: string,"is_done"?: boolean,"notes"?: string | null,"title": string
                  }
                  Update: {
                    "assigned_to"?: string | null,"created_at"?: string,"created_by"?: string | null,"done_at"?: string | null,"done_by"?: string | null,"due_date"?: string | null,"household_id"?: string,"id"?: string,"is_done"?: boolean,"notes"?: string | null,"title"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "todos_created_by_fkey"
      columns: ["created_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "todos_done_by_fkey"
      columns: ["done_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "todos_household_id_assigned_to_fkey"
      columns: ["household_id","assigned_to"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["household_id","id"]
    },{
      foreignKeyName: "todos_household_id_fkey"
      columns: ["household_id"]
isOneToOne: false
      referencedRelation: "households"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Views: {
            "measurements_daily": {
                  Row: {
                    "day": string | null,"humidity_avg": number | null,"humidity_max": number | null,"humidity_min": number | null,"pressure_avg": number | null,"pressure_max": number | null,"pressure_min": number | null,"sample_count": number | null,"station_id": string,"temperature_avg": number | null,"temperature_max": number | null,"temperature_min": number | null
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "measurements_hourly_station_id_fkey"
      columns: ["station_id"]
isOneToOne: false
      referencedRelation: "stations"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Functions: {
            "get_weather_series":
{ Args: { "range": string,"station_id": string }; Returns: Json
                           },
"insert_measurements":
{ Args: { "readings": Json,"station_id": string }; Returns: number
                           },
"report_sensor_error":
{ Args: { "station_id": string }; Returns: undefined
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
  "public": {
          Enums: {
            
          }
        }
} as const
