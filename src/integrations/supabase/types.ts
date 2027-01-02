export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.1"
  }
  public: {
    Tables: {
      acquisition_events: {
        Row: {
          campaign: string | null
          created_at: string
          id: string
          kind: string
          medium: string | null
          source: string | null
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          campaign?: string | null
          created_at?: string
          id?: string
          kind: string
          medium?: string | null
          source?: string | null
          user_id?: string | null
        }
        Update: {
          campaign?: string | null
          created_at?: string
          id?: string
          kind?: string
          medium?: string | null
          source?: string | null
          user_id?: string | null
        }
        Relationships: []
      }
      admin_money: {
        Row: {
          config: NonNullable<Json>
          id: boolean
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          config?: NonNullable<Json>
          id?: boolean
          updated_at?: string
        }
        Update: {
          config?: NonNullable<Json>
          id?: boolean
          updated_at?: string
        }
        Relationships: []
      }
      admin_notifications: {
        Row: {
          created_at: string
          id: string
          kind: string
          period_end: string | null
          plan_key: string
          read_at: string | null
          stripe_event_id: string
          subscription_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          kind: string
          period_end?: string | null
          plan_key: string
          read_at?: string | null
          stripe_event_id: string
          subscription_id: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          kind?: string
          period_end?: string | null
          plan_key?: string
          read_at?: string | null
          stripe_event_id?: string
          subscription_id?: string
          user_id?: string
        }
        Relationships: []
      }
      app_look: {
        Row: {
          config: NonNullable<Json>
          id: boolean
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          config?: NonNullable<Json>
          id?: boolean
          updated_at?: string
        }
        Update: {
          config?: NonNullable<Json>
          id?: boolean
          updated_at?: string
        }
        Relationships: []
      }
      app_secrets: {
        Row: {
          key: string
          updated_at: string
          value: string
        }
        ComputedFields: never
        Insert: {
          key: string
          updated_at?: string
          value: string
        }
        Update: {
          key?: string
          updated_at?: string
          value?: string
        }
        Relationships: []
      }
      blog_posts: {
        Row: {
          author_name: string | null
          body_markdown: string
          category: string | null
          cover_alt: string | null
          cover_url: string | null
          created_at: string
          evidence_level: string | null
          excerpt: string | null
          id: string
          level: string | null
          order_index: number | null
          published: boolean
          published_at: string | null
          reading_minutes: number | null
          references: NonNullable<Json>
          related_slugs: string[]
          review_status: string
          seo_description: string | null
          seo_title: string | null
          slug: string
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          author_name?: string | null
          body_markdown?: string
          category?: string | null
          cover_alt?: string | null
          cover_url?: string | null
          created_at?: string
          evidence_level?: string | null
          excerpt?: string | null
          id?: string
          level?: string | null
          order_index?: number | null
          published?: boolean
          published_at?: string | null
          reading_minutes?: number | null
          references?: NonNullable<Json>
          related_slugs?: string[]
          review_status?: string
          seo_description?: string | null
          seo_title?: string | null
          slug: string
          title: string
          updated_at?: string
        }
        Update: {
          author_name?: string | null
          body_markdown?: string
          category?: string | null
          cover_alt?: string | null
          cover_url?: string | null
          created_at?: string
          evidence_level?: string | null
          excerpt?: string | null
          id?: string
          level?: string | null
          order_index?: number | null
          published?: boolean
          published_at?: string | null
          reading_minutes?: number | null
          references?: NonNullable<Json>
          related_slugs?: string[]
          review_status?: string
          seo_description?: string | null
          seo_title?: string | null
          slug?: string
          title?: string
          updated_at?: string
        }
        Relationships: []
      }
      book_share_links: {
        Row: {
          book_id: string
          created_at: string
          created_by: string | null
          expires_at: string
          token: string
          used_at: string | null
        }
        ComputedFields: never
        Insert: {
          book_id: string
          created_at?: string
          created_by?: string | null
          expires_at?: string
          token?: string
          used_at?: string | null
        }
        Update: {
          book_id?: string
          created_at?: string
          created_by?: string | null
          expires_at?: string
          token?: string
          used_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "book_share_links_book_id_fkey"
            columns: ["book_id"]
            isOneToOne: false
            referencedRelation: "library_books"
            referencedColumns: ["id"]
          },
        ]
      }
      calendar_tokens: {
        Row: {
          created_at: string
          duration_min: number
          id: string
          reminder_min: number
          start_hour_activity: number
          start_hour_gym: number
          token: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          duration_min?: number
          id?: string
          reminder_min?: number
          start_hour_activity?: number
          start_hour_gym?: number
          token?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          duration_min?: number
          id?: string
          reminder_min?: number
          start_hour_activity?: number
          start_hour_gym?: number
          token?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      chat_messages: {
        Row: {
          content: string
          conversation_user_id: string
          created_at: string
          id: string
          media_type: string | null
          media_url: string | null
          sender_id: string
        }
        ComputedFields: never
        Insert: {
          content: string
          conversation_user_id: string
          created_at?: string
          id?: string
          media_type?: string | null
          media_url?: string | null
          sender_id: string
        }
        Update: {
          content?: string
          conversation_user_id?: string
          created_at?: string
          id?: string
          media_type?: string | null
          media_url?: string | null
          sender_id?: string
        }
        Relationships: []
      }
      cron_tokens: {
        Row: {
          created_at: string
          name: string
          token: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          name: string
          token?: string
          updated_at?: string
        }
        Update: {
          created_at?: string
          name?: string
          token?: string
          updated_at?: string
        }
        Relationships: []
      }
      day_completions: {
        Row: {
          completed_at: string
          created_at: string
          day_label: string
          id: string
          rpe: number | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          completed_at?: string
          created_at?: string
          day_label: string
          id?: string
          rpe?: number | null
          user_id: string
        }
        Update: {
          completed_at?: string
          created_at?: string
          day_label?: string
          id?: string
          rpe?: number | null
          user_id?: string
        }
        Relationships: []
      }
      email_send_log: {
        Row: {
          created_at: string
          error_message: string | null
          id: string
          message_id: string | null
          metadata: Json | null
          recipient_email: string
          status: string
          template_name: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          error_message?: string | null
          id?: string
          message_id?: string | null
          metadata?: Json | null
          recipient_email: string
          status: string
          template_name: string
        }
        Update: {
          created_at?: string
          error_message?: string | null
          id?: string
          message_id?: string | null
          metadata?: Json | null
          recipient_email?: string
          status?: string
          template_name?: string
        }
        Relationships: []
      }
      email_send_state: {
        Row: {
          auth_email_ttl_minutes: number
          batch_size: number
          id: number
          retry_after_until: string | null
          send_delay_ms: number
          transactional_email_ttl_minutes: number
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          auth_email_ttl_minutes?: number
          batch_size?: number
          id?: number
          retry_after_until?: string | null
          send_delay_ms?: number
          transactional_email_ttl_minutes?: number
          updated_at?: string
        }
        Update: {
          auth_email_ttl_minutes?: number
          batch_size?: number
          id?: number
          retry_after_until?: string | null
          send_delay_ms?: number
          transactional_email_ttl_minutes?: number
          updated_at?: string
        }
        Relationships: []
      }
      email_template_overrides: {
        Row: {
          enabled: boolean
          html: string
          subject: string
          template_name: string
          updated_at: string
          updated_by: string | null
        }
        ComputedFields: never
        Insert: {
          enabled?: boolean
          html: string
          subject: string
          template_name: string
          updated_at?: string
          updated_by?: string | null
        }
        Update: {
          enabled?: boolean
          html?: string
          subject?: string
          template_name?: string
          updated_at?: string
          updated_by?: string | null
        }
        Relationships: []
      }
      email_unsubscribe_tokens: {
        Row: {
          created_at: string
          email: string
          id: string
          token: string
          used_at: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          id?: string
          token: string
          used_at?: string | null
        }
        Update: {
          created_at?: string
          email?: string
          id?: string
          token?: string
          used_at?: string | null
        }
        Relationships: []
      }
      entitlements: {
        Row: {
          created_at: string
          expires_at: string | null
          external_id: string | null
          id: string
          plan: string
          source: string
          starts_at: string
          status: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          expires_at?: string | null
          external_id?: string | null
          id?: string
          plan: string
          source: string
          starts_at?: string
          status?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          expires_at?: string | null
          external_id?: string | null
          id?: string
          plan?: string
          source?: string
          starts_at?: string
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      equipment: {
        Row: {
          id: string
          name: string
          slug: string
          sort: number
        }
        ComputedFields: never
        Insert: {
          id?: string
          name: string
          slug: string
          sort?: number
        }
        Update: {
          id?: string
          name?: string
          slug?: string
          sort?: number
        }
        Relationships: []
      }
      exercise_categories: {
        Row: {
          category_id: string
          exercise_id: string
        }
        ComputedFields: never
        Insert: {
          category_id: string
          exercise_id: string
        }
        Update: {
          category_id?: string
          exercise_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_categories_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "exercise_categories_catalog"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "exercise_categories_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_categories_catalog: {
        Row: {
          id: string
          name: string
          slug: string
          sort: number
        }
        ComputedFields: never
        Insert: {
          id?: string
          name: string
          slug: string
          sort?: number
        }
        Update: {
          id?: string
          name?: string
          slug?: string
          sort?: number
        }
        Relationships: []
      }
      exercise_equipment: {
        Row: {
          equipment_id: string
          exercise_id: string
        }
        ComputedFields: never
        Insert: {
          equipment_id: string
          exercise_id: string
        }
        Update: {
          equipment_id?: string
          exercise_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_equipment_equipment_id_fkey"
            columns: ["equipment_id"]
            isOneToOne: false
            referencedRelation: "equipment"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "exercise_equipment_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_favorites: {
        Row: {
          created_at: string
          exercise_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          exercise_id: string
          user_id: string
        }
        Update: {
          created_at?: string
          exercise_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_favorites_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_media: {
        Row: {
          created_at: string
          exercise_id: string
          id: string
          kind: string
          license: string | null
          license_author: string | null
          sort: number
          source: string
          source_url: string | null
          status: string
          url: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          exercise_id: string
          id?: string
          kind: string
          license?: string | null
          license_author?: string | null
          sort?: number
          source?: string
          source_url?: string | null
          status?: string
          url: string
        }
        Update: {
          created_at?: string
          exercise_id?: string
          id?: string
          kind?: string
          license?: string | null
          license_author?: string | null
          sort?: number
          source?: string
          source_url?: string | null
          status?: string
          url?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_media_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_muscles: {
        Row: {
          exercise_id: string
          muscle_id: string
          role: string
        }
        ComputedFields: never
        Insert: {
          exercise_id: string
          muscle_id: string
          role?: string
        }
        Update: {
          exercise_id?: string
          muscle_id?: string
          role?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_muscles_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "exercise_muscles_muscle_id_fkey"
            columns: ["muscle_id"]
            isOneToOne: false
            referencedRelation: "muscles"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_recent: {
        Row: {
          exercise_id: string
          user_id: string
          viewed_at: string
        }
        ComputedFields: never
        Insert: {
          exercise_id: string
          user_id: string
          viewed_at?: string
        }
        Update: {
          exercise_id?: string
          user_id?: string
          viewed_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_recent_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_relations: {
        Row: {
          exercise_id: string
          kind: string
          related_id: string
        }
        ComputedFields: never
        Insert: {
          exercise_id: string
          kind: string
          related_id: string
        }
        Update: {
          exercise_id?: string
          kind?: string
          related_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "exercise_relations_exercise_id_fkey"
            columns: ["exercise_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "exercise_relations_related_id_fkey"
            columns: ["related_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      exercise_user_preferences: {
        Row: {
          created_at: string
          id: string
          last_used_at: string
          original_exercise_name: string
          preferred_exercise_name: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          last_used_at?: string
          original_exercise_name: string
          preferred_exercise_name?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          last_used_at?: string
          original_exercise_name?: string
          preferred_exercise_name?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      exercises: {
        Row: {
          alt_names: string[]
          alternative_id: string | null
          common_mistakes: string[]
          created_at: string
          description: string | null
          exercise_type: string | null
          fatigue_level: string | null
          high_tension: boolean
          id: string
          image_generated_at: string | null
          image_url: string | null
          instructions: string[]
          is_progressable: boolean
          is_stable: boolean
          level: number | null
          license: string | null
          license_author: string | null
          load_level: string | null
          mechanic: string | null
          media_error: string | null
          media_style_version: number | null
          movement_pattern: string | null
          muscle_group: string | null
          name: string
          priority: number | null
          progression_order: number | null
          recommended_order: number | null
          reviewed_at: string | null
          safety_notes: string[]
          skill_tag: string | null
          slug: string | null
          source: string
          source_ref: string | null
          source_url: string | null
          status: string
          stimulus_type: string | null
          tips: string[]
          tracking_mode: string | null
          updated_at: string
          video_generated_at: string | null
          video_job_id: string | null
          video_priority: number | null
          video_url: string | null
        }
        ComputedFields: never
        Insert: {
          alt_names?: string[]
          alternative_id?: string | null
          common_mistakes?: string[]
          created_at?: string
          description?: string | null
          exercise_type?: string | null
          fatigue_level?: string | null
          high_tension?: boolean
          id?: string
          image_generated_at?: string | null
          image_url?: string | null
          instructions?: string[]
          is_progressable?: boolean
          is_stable?: boolean
          level?: number | null
          license?: string | null
          license_author?: string | null
          load_level?: string | null
          mechanic?: string | null
          media_error?: string | null
          media_style_version?: number | null
          movement_pattern?: string | null
          muscle_group?: string | null
          name: string
          priority?: number | null
          progression_order?: number | null
          recommended_order?: number | null
          reviewed_at?: string | null
          safety_notes?: string[]
          skill_tag?: string | null
          slug?: string | null
          source?: string
          source_ref?: string | null
          source_url?: string | null
          status?: string
          stimulus_type?: string | null
          tips?: string[]
          tracking_mode?: string | null
          updated_at?: string
          video_generated_at?: string | null
          video_job_id?: string | null
          video_priority?: number | null
          video_url?: string | null
        }
        Update: {
          alt_names?: string[]
          alternative_id?: string | null
          common_mistakes?: string[]
          created_at?: string
          description?: string | null
          exercise_type?: string | null
          fatigue_level?: string | null
          high_tension?: boolean
          id?: string
          image_generated_at?: string | null
          image_url?: string | null
          instructions?: string[]
          is_progressable?: boolean
          is_stable?: boolean
          level?: number | null
          license?: string | null
          license_author?: string | null
          load_level?: string | null
          mechanic?: string | null
          media_error?: string | null
          media_style_version?: number | null
          movement_pattern?: string | null
          muscle_group?: string | null
          name?: string
          priority?: number | null
          progression_order?: number | null
          recommended_order?: number | null
          reviewed_at?: string | null
          safety_notes?: string[]
          skill_tag?: string | null
          slug?: string | null
          source?: string
          source_ref?: string | null
          source_url?: string | null
          status?: string
          stimulus_type?: string | null
          tips?: string[]
          tracking_mode?: string | null
          updated_at?: string
          video_generated_at?: string | null
          video_job_id?: string | null
          video_priority?: number | null
          video_url?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "exercises_alternative_id_fkey"
            columns: ["alternative_id"]
            isOneToOne: false
            referencedRelation: "exercises"
            referencedColumns: ["id"]
          },
        ]
      }
      external_activities: {
        Row: {
          category: string
          color: string
          created_at: string
          day_of_week: number
          duration_min: number
          icon: string | null
          id: string
          note: string | null
          start_hour: number
          start_minute: number
          title: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          category?: string
          color?: string
          created_at?: string
          day_of_week: number
          duration_min?: number
          icon?: string | null
          id?: string
          note?: string | null
          start_hour?: number
          start_minute?: number
          title: string
          updated_at?: string
          user_id: string
        }
        Update: {
          category?: string
          color?: string
          created_at?: string
          day_of_week?: number
          duration_min?: number
          icon?: string | null
          id?: string
          note?: string | null
          start_hour?: number
          start_minute?: number
          title?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      friend_codes: {
        Row: {
          code: string
          muscle_levels: NonNullable<Json>
          user_id: string
        }
        ComputedFields: never
        Insert: {
          code: string
          muscle_levels?: NonNullable<Json>
          user_id: string
        }
        Update: {
          code?: string
          muscle_levels?: NonNullable<Json>
          user_id?: string
        }
        Relationships: []
      }
      friend_group_members: {
        Row: {
          created_at: string
          declined_at: string | null
          group_id: string
          invited_by: string | null
          is_admin: boolean
          joined_at: string | null
          muted: boolean
          read_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          declined_at?: string | null
          group_id: string
          invited_by?: string | null
          is_admin?: boolean
          joined_at?: string | null
          muted?: boolean
          read_at?: string | null
          user_id: string
        }
        Update: {
          created_at?: string
          declined_at?: string | null
          group_id?: string
          invited_by?: string | null
          is_admin?: boolean
          joined_at?: string | null
          muted?: boolean
          read_at?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "friend_group_members_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "friend_groups"
            referencedColumns: ["id"]
          },
        ]
      }
      friend_groups: {
        Row: {
          created_at: string
          created_by: string | null
          description: string
          id: string
          name: string
          photo_url: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by?: string | null
          description?: string
          id?: string
          name: string
          photo_url?: string | null
        }
        Update: {
          created_at?: string
          created_by?: string | null
          description?: string
          id?: string
          name?: string
          photo_url?: string | null
        }
        Relationships: []
      }
      friend_requests: {
        Row: {
          created_at: string
          declined_at: string | null
          from_user: string
          to_user: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          declined_at?: string | null
          from_user: string
          to_user: string
        }
        Update: {
          created_at?: string
          declined_at?: string | null
          from_user?: string
          to_user?: string
        }
        Relationships: []
      }
      friend_showcase: {
        Row: {
          medals: NonNullable<Json>
          medals_public: boolean
          routines_public: boolean
          user_id: string
          workouts_public: boolean
        }
        ComputedFields: never
        Insert: {
          medals?: NonNullable<Json>
          medals_public?: boolean
          routines_public?: boolean
          user_id: string
          workouts_public?: boolean
        }
        Update: {
          medals?: NonNullable<Json>
          medals_public?: boolean
          routines_public?: boolean
          user_id?: string
          workouts_public?: boolean
        }
        Relationships: []
      }
      friendships: {
        Row: {
          created_at: string
          user_a: string
          user_b: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          user_a: string
          user_b: string
        }
        Update: {
          created_at?: string
          user_a?: string
          user_b?: string
        }
        Relationships: []
      }
      goal_physiques: {
        Row: {
          created_at: string
          description: string
          id: string
          image_url: string
          name: string
          sort_order: number
          updated_at: string
          user_id: string | null
          visible: boolean
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          description?: string
          id?: string
          image_url: string
          name: string
          sort_order?: number
          updated_at?: string
          user_id?: string | null
          visible?: boolean
        }
        Update: {
          created_at?: string
          description?: string
          id?: string
          image_url?: string
          name?: string
          sort_order?: number
          updated_at?: string
          user_id?: string | null
          visible?: boolean
        }
        Relationships: []
      }
      google_calendar_tokens: {
        Row: {
          access_token: string
          calendar_id: string | null
          created_at: string
          expiry_at: string
          id: string
          last_sync_at: string | null
          refresh_token: string
          scope: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          access_token: string
          calendar_id?: string | null
          created_at?: string
          expiry_at: string
          id?: string
          last_sync_at?: string | null
          refresh_token: string
          scope?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          access_token?: string
          calendar_id?: string | null
          created_at?: string
          expiry_at?: string
          id?: string
          last_sync_at?: string | null
          refresh_token?: string
          scope?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      group_message_cheers: {
        Row: {
          message_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          message_id: string
          user_id: string
        }
        Update: {
          message_id?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "group_message_cheers_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "group_messages"
            referencedColumns: ["id"]
          },
        ]
      }
      group_message_images: {
        Row: {
          data: string
          message_id: string
          page: number
        }
        ComputedFields: never
        Insert: {
          data: string
          message_id: string
          page?: number
        }
        Update: {
          data?: string
          message_id?: string
          page?: number
        }
        Relationships: [
          {
            foreignKeyName: "group_message_images_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: false
            referencedRelation: "group_messages"
            referencedColumns: ["id"]
          },
        ]
      }
      group_message_routines: {
        Row: {
          author: string
          cover_url: string | null
          days: NonNullable<Json>
          message_id: string
          name: string
          preview: NonNullable<Json>
          print: string
        }
        ComputedFields: never
        Insert: {
          author: string
          cover_url?: string | null
          days: NonNullable<Json>
          message_id: string
          name: string
          preview: NonNullable<Json>
          print: string
        }
        Update: {
          author?: string
          cover_url?: string | null
          days?: NonNullable<Json>
          message_id?: string
          name?: string
          preview?: NonNullable<Json>
          print?: string
        }
        Relationships: [
          {
            foreignKeyName: "group_message_routines_message_id_fkey"
            columns: ["message_id"]
            isOneToOne: true
            referencedRelation: "group_messages"
            referencedColumns: ["id"]
          },
        ]
      }
      group_messages: {
        Row: {
          body: string
          created_at: string
          group_id: string
          id: string
          kind: string
          pages: number
          ratio: number | null
          user_id: string
          workout_day: string | null
        }
        ComputedFields: never
        Insert: {
          body: string
          created_at?: string
          group_id: string
          id?: string
          kind?: string
          pages?: number
          ratio?: number | null
          user_id: string
          workout_day?: string | null
        }
        Update: {
          body?: string
          created_at?: string
          group_id?: string
          id?: string
          kind?: string
          pages?: number
          ratio?: number | null
          user_id?: string
          workout_day?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "group_messages_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "friend_groups"
            referencedColumns: ["id"]
          },
        ]
      }
      launch_state: {
        Row: {
          apple_ok: boolean
          checked_at: string
          notified_at: string | null
          version_id: string
        }
        ComputedFields: never
        Insert: {
          apple_ok?: boolean
          checked_at?: string
          notified_at?: string | null
          version_id: string
        }
        Update: {
          apple_ok?: boolean
          checked_at?: string
          notified_at?: string | null
          version_id?: string
        }
        Relationships: []
      }
      leads: {
        Row: {
          created_at: string
          email: string
          id: string
          occupation: string | null
          quiz_answers: NonNullable<Json>
          source: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          id?: string
          occupation?: string | null
          quiz_answers?: NonNullable<Json>
          source?: string
        }
        Update: {
          created_at?: string
          email?: string
          id?: string
          occupation?: string | null
          quiz_answers?: NonNullable<Json>
          source?: string
        }
        Relationships: []
      }
      library_books: {
        Row: {
          buy_url: string | null
          buy_url_live: string | null
          buy_url_test: string | null
          cover_path: string | null
          created_at: string
          description: string
          file_path: string | null
          folder: string
          id: string
          is_folder: boolean
          is_pack: boolean
          kind: string
          pack_items: string[]
          pages: number | null
          parent_id: string | null
          price: string
          published: boolean
          reading_minutes: number | null
          sort_order: number
          title: string
          updated_at: string
          video_url: string | null
        }
        ComputedFields: never
        Insert: {
          buy_url?: string | null
          buy_url_live?: string | null
          buy_url_test?: string | null
          cover_path?: string | null
          created_at?: string
          description?: string
          file_path?: string | null
          folder: string
          id?: string
          is_folder?: boolean
          is_pack?: boolean
          kind?: string
          pack_items?: string[]
          pages?: number | null
          parent_id?: string | null
          price?: string
          published?: boolean
          reading_minutes?: number | null
          sort_order?: number
          title?: string
          updated_at?: string
          video_url?: string | null
        }
        Update: {
          buy_url?: string | null
          buy_url_live?: string | null
          buy_url_test?: string | null
          cover_path?: string | null
          created_at?: string
          description?: string
          file_path?: string | null
          folder?: string
          id?: string
          is_folder?: boolean
          is_pack?: boolean
          kind?: string
          pack_items?: string[]
          pages?: number | null
          parent_id?: string | null
          price?: string
          published?: boolean
          reading_minutes?: number | null
          sort_order?: number
          title?: string
          updated_at?: string
          video_url?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "library_books_parent_id_fkey"
            columns: ["parent_id"]
            isOneToOne: false
            referencedRelation: "library_books"
            referencedColumns: ["id"]
          },
        ]
      }
      metrics_excluded_users: {
        Row: {
          created_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          user_id?: string
        }
        Relationships: []
      }
      muscles: {
        Row: {
          filter_group: string | null
          id: string
          name: string
          slug: string
          sort: number
        }
        ComputedFields: never
        Insert: {
          filter_group?: string | null
          id?: string
          name: string
          slug: string
          sort?: number
        }
        Update: {
          filter_group?: string | null
          id?: string
          name?: string
          slug?: string
          sort?: number
        }
        Relationships: []
      }
      notifications: {
        Row: {
          created_at: string
          id: string
          message: string
          read: boolean
          ref: string | null
          title: string
          type: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          message: string
          read?: boolean
          ref?: string | null
          title: string
          type?: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          message?: string
          read?: boolean
          ref?: string | null
          title?: string
          type?: string
          user_id?: string
        }
        Relationships: []
      }
      nutrition_plan: {
        Row: {
          created_at: string
          id: string
          macros_json: NonNullable<Json>
          meals_json: NonNullable<Json>
          updated_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          macros_json: NonNullable<Json>
          meals_json: NonNullable<Json>
          updated_at?: string | null
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          macros_json?: NonNullable<Json>
          meals_json?: NonNullable<Json>
          updated_at?: string | null
          user_id?: string
        }
        Relationships: []
      }
      onboarding: {
        Row: {
          age: number | null
          allergies: string | null
          availability: Json | null
          created_at: string
          equipment_type: string
          goal: string | null
          goal_photo_url: string | null
          height: number | null
          id: string
          initial_tests: Json | null
          injuries: string | null
          intensity_level: number | null
          nutrition_preferences: string | null
          occupation: string | null
          primary_focus: string | null
          sex: string | null
          specific_goal: string | null
          sports: string | null
          user_id: string
          weight: number | null
        }
        ComputedFields: never
        Insert: {
          age?: number | null
          allergies?: string | null
          availability?: Json | null
          created_at?: string
          equipment_type?: string
          goal?: string | null
          goal_photo_url?: string | null
          height?: number | null
          id?: string
          initial_tests?: Json | null
          injuries?: string | null
          intensity_level?: number | null
          nutrition_preferences?: string | null
          occupation?: string | null
          primary_focus?: string | null
          sex?: string | null
          specific_goal?: string | null
          sports?: string | null
          user_id: string
          weight?: number | null
        }
        Update: {
          age?: number | null
          allergies?: string | null
          availability?: Json | null
          created_at?: string
          equipment_type?: string
          goal?: string | null
          goal_photo_url?: string | null
          height?: number | null
          id?: string
          initial_tests?: Json | null
          injuries?: string | null
          intensity_level?: number | null
          nutrition_preferences?: string | null
          occupation?: string | null
          primary_focus?: string | null
          sex?: string | null
          specific_goal?: string | null
          sports?: string | null
          user_id?: string
          weight?: number | null
        }
        Relationships: []
      }
      payment_reminders: {
        Row: {
          body: string
          id: string
          recipient_email: string
          sent_at: string
          sent_by: string | null
          subject: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          body: string
          id?: string
          recipient_email: string
          sent_at?: string
          sent_by?: string | null
          subject: string
          user_id: string
        }
        Update: {
          body?: string
          id?: string
          recipient_email?: string
          sent_at?: string
          sent_by?: string | null
          subject?: string
          user_id?: string
        }
        Relationships: []
      }
      personal_records: {
        Row: {
          achieved_at: string
          created_at: string
          estimated_1rm: number | null
          exercise_name: string
          id: string
          reps: number
          user_id: string
          weight: number
        }
        ComputedFields: never
        Insert: {
          achieved_at?: string
          created_at?: string
          estimated_1rm?: number | null
          exercise_name: string
          id?: string
          reps: number
          user_id: string
          weight: number
        }
        Update: {
          achieved_at?: string
          created_at?: string
          estimated_1rm?: number | null
          exercise_name?: string
          id?: string
          reps?: number
          user_id?: string
          weight?: number
        }
        Relationships: []
      }
      product_configs: {
        Row: {
          accepting_new_subscriptions: boolean
          billing_interval: string
          created_at: string
          cta: string
          currency: string
          description: string
          enabled: boolean
          features: NonNullable<Json>
          key: string
          max_clients: number
          name: string
          not_included: NonNullable<Json>
          price: number
          publicly_visible: boolean
          sort_order: number
          stripe_price_id_live: string | null
          stripe_price_id_test: string | null
          tagline: string
          trial_days: number
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          accepting_new_subscriptions?: boolean
          billing_interval?: string
          created_at?: string
          cta?: string
          currency?: string
          description?: string
          enabled?: boolean
          features?: NonNullable<Json>
          key: string
          max_clients?: number
          name: string
          not_included?: NonNullable<Json>
          price?: number
          publicly_visible?: boolean
          sort_order?: number
          stripe_price_id_live?: string | null
          stripe_price_id_test?: string | null
          tagline?: string
          trial_days?: number
          updated_at?: string
        }
        Update: {
          accepting_new_subscriptions?: boolean
          billing_interval?: string
          created_at?: string
          cta?: string
          currency?: string
          description?: string
          enabled?: boolean
          features?: NonNullable<Json>
          key?: string
          max_clients?: number
          name?: string
          not_included?: NonNullable<Json>
          price?: number
          publicly_visible?: boolean
          sort_order?: number
          stripe_price_id_live?: string | null
          stripe_price_id_test?: string | null
          tagline?: string
          trial_days?: number
          updated_at?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          avatar_public: boolean
          avatar_url: string | null
          created_at: string
          cycle_start_date: string | null
          email: string
          id: string
          lifecycle_emails_sent: string[]
          name: string | null
          name_public: boolean
          payment_status: string
          plan_status: string
          progress_public: boolean
          referral_code: string | null
          referred_by: string | null
          renewal_decision: string | null
          renewal_decision_at: string | null
          renewal_prompt_shown_at: string | null
          renewal_reminder_sent_at: string | null
          stripe_customer_id: string | null
          stripe_payment_id: string | null
          subscription_end: string | null
          subscription_status: string | null
          subscription_tier: string | null
          travel_equipment: string | null
          travel_mode_until: string | null
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          avatar_public?: boolean
          avatar_url?: string | null
          created_at?: string
          cycle_start_date?: string | null
          email: string
          id?: string
          lifecycle_emails_sent?: string[]
          name?: string | null
          name_public?: boolean
          payment_status?: string
          plan_status?: string
          progress_public?: boolean
          referral_code?: string | null
          referred_by?: string | null
          renewal_decision?: string | null
          renewal_decision_at?: string | null
          renewal_prompt_shown_at?: string | null
          renewal_reminder_sent_at?: string | null
          stripe_customer_id?: string | null
          stripe_payment_id?: string | null
          subscription_end?: string | null
          subscription_status?: string | null
          subscription_tier?: string | null
          travel_equipment?: string | null
          travel_mode_until?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          avatar_public?: boolean
          avatar_url?: string | null
          created_at?: string
          cycle_start_date?: string | null
          email?: string
          id?: string
          lifecycle_emails_sent?: string[]
          name?: string | null
          name_public?: boolean
          payment_status?: string
          plan_status?: string
          progress_public?: boolean
          referral_code?: string | null
          referred_by?: string | null
          renewal_decision?: string | null
          renewal_decision_at?: string | null
          renewal_prompt_shown_at?: string | null
          renewal_reminder_sent_at?: string | null
          stripe_customer_id?: string | null
          stripe_payment_id?: string | null
          subscription_end?: string | null
          subscription_status?: string | null
          subscription_tier?: string | null
          travel_equipment?: string | null
          travel_mode_until?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      progress_photos: {
        Row: {
          created_at: string
          id: string
          note: string | null
          photo_url: string
          scan_history_id: string | null
          taken_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          note?: string | null
          photo_url: string
          scan_history_id?: string | null
          taken_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          note?: string | null
          photo_url?: string
          scan_history_id?: string | null
          taken_at?: string
          user_id?: string
        }
        Relationships: []
      }
      rate_limits: {
        Row: {
          created_at: string
          id: number
          key: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: number
          key: string
        }
        Update: {
          created_at?: string
          id?: number
          key?: string
        }
        Relationships: []
      }
      referrals: {
        Row: {
          created_at: string
          id: string
          referral_code: string
          referred_email: string | null
          referred_user_id: string | null
          referrer_user_id: string
          reward_applied: boolean
          status: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          referral_code: string
          referred_email?: string | null
          referred_user_id?: string | null
          referrer_user_id: string
          reward_applied?: boolean
          status?: string
        }
        Update: {
          created_at?: string
          id?: string
          referral_code?: string
          referred_email?: string | null
          referred_user_id?: string | null
          referrer_user_id?: string
          reward_applied?: boolean
          status?: string
        }
        Relationships: []
      }
      roadmap_items: {
        Row: {
          ai_reason: string
          created_at: string
          description: string
          effort: string
          evidence: string
          id: string
          position: number
          source: string
          status: string
          title: string
          updated_at: string
          version_id: string | null
        }
        ComputedFields: never
        Insert: {
          ai_reason?: string
          created_at?: string
          description?: string
          effort?: string
          evidence?: string
          id?: string
          position?: number
          source?: string
          status?: string
          title: string
          updated_at?: string
          version_id?: string | null
        }
        Update: {
          ai_reason?: string
          created_at?: string
          description?: string
          effort?: string
          evidence?: string
          id?: string
          position?: number
          source?: string
          status?: string
          title?: string
          updated_at?: string
          version_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "roadmap_items_version_id_fkey"
            columns: ["version_id"]
            isOneToOne: false
            referencedRelation: "roadmap_versions"
            referencedColumns: ["id"]
          },
        ]
      }
      roadmap_versions: {
        Row: {
          id: string
          is_current: boolean
          objective: string
          phase: number
          position: number
          release_notes: string
          release_stage: string
          seed_initialized: boolean
          title: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          id: string
          is_current?: boolean
          objective?: string
          phase?: number
          position?: number
          release_notes?: string
          release_stage?: string
          seed_initialized?: boolean
          title: string
          updated_at?: string
        }
        Update: {
          id?: string
          is_current?: boolean
          objective?: string
          phase?: number
          position?: number
          release_notes?: string
          release_stage?: string
          seed_initialized?: boolean
          title?: string
          updated_at?: string
        }
        Relationships: []
      }
      routine_links: {
        Row: {
          code: string
          cover_url: string | null
          created_at: string
          days: NonNullable<Json>
          name: string
          owner: string
          print: string
        }
        ComputedFields: never
        Insert: {
          code?: string
          cover_url?: string | null
          created_at?: string
          days: NonNullable<Json>
          name: string
          owner: string
          print: string
        }
        Update: {
          code?: string
          cover_url?: string | null
          created_at?: string
          days?: NonNullable<Json>
          name?: string
          owner?: string
          print?: string
        }
        Relationships: []
      }
      routine_shares: {
        Row: {
          accepted: boolean
          by_link: boolean
          cover_url: string | null
          created_at: string
          days: NonNullable<Json>
          from_key: string | null
          from_user: string
          id: string
          name: string
          print: string
          to_key: string | null
          to_user: string
        }
        ComputedFields: never
        Insert: {
          accepted?: boolean
          by_link?: boolean
          cover_url?: string | null
          created_at?: string
          days: NonNullable<Json>
          from_key?: string | null
          from_user: string
          id?: string
          name: string
          print: string
          to_key?: string | null
          to_user: string
        }
        Update: {
          accepted?: boolean
          by_link?: boolean
          cover_url?: string | null
          created_at?: string
          days?: NonNullable<Json>
          from_key?: string | null
          from_user?: string
          id?: string
          name?: string
          print?: string
          to_key?: string | null
          to_user?: string
        }
        Relationships: []
      }
      routine_template_authors: {
        Row: {
          author_id: string
          created_at: string
          source_id: string
          template_id: string
        }
        ComputedFields: never
        Insert: {
          author_id: string
          created_at?: string
          source_id: string
          template_id: string
        }
        Update: {
          author_id?: string
          created_at?: string
          source_id?: string
          template_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "routine_template_authors_template_id_fkey"
            columns: ["template_id"]
            isOneToOne: true
            referencedRelation: "routine_templates"
            referencedColumns: ["id"]
          },
        ]
      }
      routine_templates: {
        Row: {
          author_name: string | null
          cover_url: string | null
          created_at: string
          days: NonNullable<Json>
          description: string | null
          id: string
          in_review: boolean
          is_public: boolean
          name: string
          review_note: string | null
        }
        ComputedFields: never
        Insert: {
          author_name?: string | null
          cover_url?: string | null
          created_at?: string
          days?: NonNullable<Json>
          description?: string | null
          id?: string
          in_review?: boolean
          is_public?: boolean
          name: string
          review_note?: string | null
        }
        Update: {
          author_name?: string | null
          cover_url?: string | null
          created_at?: string
          days?: NonNullable<Json>
          description?: string | null
          id?: string
          in_review?: boolean
          is_public?: boolean
          name?: string
          review_note?: string | null
        }
        Relationships: []
      }
      scan_cache: {
        Row: {
          aspect: number
          created_at: string
          id: string
          mean: number
          prints: NonNullable<Json>
          result: NonNullable<Json>
          version: string
          views: string
        }
        ComputedFields: never
        Insert: {
          aspect: number
          created_at?: string
          id?: string
          mean: number
          prints: NonNullable<Json>
          result: NonNullable<Json>
          version: string
          views: string
        }
        Update: {
          aspect?: number
          created_at?: string
          id?: string
          mean?: number
          prints?: NonNullable<Json>
          result?: NonNullable<Json>
          version?: string
          views?: string
        }
        Relationships: []
      }
      scan_card_uploads: {
        Row: {
          anon_session_id: string | null
          created_at: string
          id: string
          storage_path: string
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          anon_session_id?: string | null
          created_at?: string
          id?: string
          storage_path: string
          user_id?: string | null
        }
        Update: {
          anon_session_id?: string | null
          created_at?: string
          id?: string
          storage_path?: string
          user_id?: string | null
        }
        Relationships: []
      }
      scan_history: {
        Row: {
          aesthetic_age: number | null
          attractiveness: number | null
          back_photo_url: string | null
          created_at: string
          current_photo_url: string | null
          emailed_to: string | null
          id: string
          months_with_plan: number | null
          months_without_plan: number | null
          objective_photo_url: string | null
          percentile: number | null
          physique: number | null
          potential: number | null
          result: NonNullable<Json>
          similarity: number | null
          style: number | null
          taken_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          aesthetic_age?: number | null
          attractiveness?: number | null
          back_photo_url?: string | null
          created_at?: string
          current_photo_url?: string | null
          emailed_to?: string | null
          id?: string
          months_with_plan?: number | null
          months_without_plan?: number | null
          objective_photo_url?: string | null
          percentile?: number | null
          physique?: number | null
          potential?: number | null
          result: NonNullable<Json>
          similarity?: number | null
          style?: number | null
          taken_at?: string
          user_id: string
        }
        Update: {
          aesthetic_age?: number | null
          attractiveness?: number | null
          back_photo_url?: string | null
          created_at?: string
          current_photo_url?: string | null
          emailed_to?: string | null
          id?: string
          months_with_plan?: number | null
          months_without_plan?: number | null
          objective_photo_url?: string | null
          percentile?: number | null
          physique?: number | null
          potential?: number | null
          result?: NonNullable<Json>
          similarity?: number | null
          style?: number | null
          taken_at?: string
          user_id?: string
        }
        Relationships: []
      }
      scan_leads: {
        Row: {
          consent: boolean
          created_at: string
          email: string | null
          goal: string
          id: string
          name: string
          result: Json | null
          user_id: string | null
          whatsapp: string | null
        }
        ComputedFields: never
        Insert: {
          consent?: boolean
          created_at?: string
          email?: string | null
          goal: string
          id?: string
          name: string
          result?: Json | null
          user_id?: string | null
          whatsapp?: string | null
        }
        Update: {
          consent?: boolean
          created_at?: string
          email?: string | null
          goal?: string
          id?: string
          name?: string
          result?: Json | null
          user_id?: string | null
          whatsapp?: string | null
        }
        Relationships: []
      }
      settings: {
        Row: {
          apk_download_enabled: boolean
          app_store_url: string
          booking_url: string
          contact_email: string | null
          contact_phone: string | null
          created_at: string
          ebooks: NonNullable<Json>
          free_campaign: boolean
          guide_ebook_url: string | null
          hero_video_poster_url: string | null
          hero_video_url: string | null
          id: string
          landing_ebooks_count: number
          landing_recommendations_count: number
          mac_app_store_url: string
          payment_link_full_live: string | null
          payment_link_full_test: string | null
          payment_link_live: string | null
          payment_link_test: string | null
          payment_link_training_live: string | null
          payment_link_training_test: string | null
          payment_link_transform_live: string | null
          payment_link_transform_test: string | null
          payment_link_yearly_live: string | null
          payment_link_yearly_test: string | null
          payment_mode: string
          play_store_url: string
          price_id_full_live: string | null
          price_id_full_test: string | null
          price_id_live: string | null
          price_id_test: string | null
          price_id_training_live: string | null
          price_id_training_test: string | null
          price_id_transform_live: string | null
          price_id_transform_test: string | null
          price_id_yearly_live: string | null
          price_id_yearly_test: string | null
          recommendations: NonNullable<Json>
          referral_coupon_id: string | null
          show_app_download: boolean
          show_blog: boolean
          show_ebooks: boolean
          show_plan_coach: boolean
          show_plan_free: boolean
          show_plan_plus: boolean
          show_recommendations: boolean
          social_links: NonNullable<Json>
          trainer_bio: string | null
          trainer_name: string | null
          trainer_photo_url: string | null
          transformation_slots: number
          updated_at: string
          yearly_price_eur: number | null
        }
        ComputedFields: never
        Insert: {
          apk_download_enabled?: boolean
          app_store_url?: string
          booking_url?: string
          contact_email?: string | null
          contact_phone?: string | null
          created_at?: string
          ebooks?: NonNullable<Json>
          free_campaign?: boolean
          guide_ebook_url?: string | null
          hero_video_poster_url?: string | null
          hero_video_url?: string | null
          id?: string
          landing_ebooks_count?: number
          landing_recommendations_count?: number
          mac_app_store_url?: string
          payment_link_full_live?: string | null
          payment_link_full_test?: string | null
          payment_link_live?: string | null
          payment_link_test?: string | null
          payment_link_training_live?: string | null
          payment_link_training_test?: string | null
          payment_link_transform_live?: string | null
          payment_link_transform_test?: string | null
          payment_link_yearly_live?: string | null
          payment_link_yearly_test?: string | null
          payment_mode?: string
          play_store_url?: string
          price_id_full_live?: string | null
          price_id_full_test?: string | null
          price_id_live?: string | null
          price_id_test?: string | null
          price_id_training_live?: string | null
          price_id_training_test?: string | null
          price_id_transform_live?: string | null
          price_id_transform_test?: string | null
          price_id_yearly_live?: string | null
          price_id_yearly_test?: string | null
          recommendations?: NonNullable<Json>
          referral_coupon_id?: string | null
          show_app_download?: boolean
          show_blog?: boolean
          show_ebooks?: boolean
          show_plan_coach?: boolean
          show_plan_free?: boolean
          show_plan_plus?: boolean
          show_recommendations?: boolean
          social_links?: NonNullable<Json>
          trainer_bio?: string | null
          trainer_name?: string | null
          trainer_photo_url?: string | null
          transformation_slots?: number
          updated_at?: string
          yearly_price_eur?: number | null
        }
        Update: {
          apk_download_enabled?: boolean
          app_store_url?: string
          booking_url?: string
          contact_email?: string | null
          contact_phone?: string | null
          created_at?: string
          ebooks?: NonNullable<Json>
          free_campaign?: boolean
          guide_ebook_url?: string | null
          hero_video_poster_url?: string | null
          hero_video_url?: string | null
          id?: string
          landing_ebooks_count?: number
          landing_recommendations_count?: number
          mac_app_store_url?: string
          payment_link_full_live?: string | null
          payment_link_full_test?: string | null
          payment_link_live?: string | null
          payment_link_test?: string | null
          payment_link_training_live?: string | null
          payment_link_training_test?: string | null
          payment_link_transform_live?: string | null
          payment_link_transform_test?: string | null
          payment_link_yearly_live?: string | null
          payment_link_yearly_test?: string | null
          payment_mode?: string
          play_store_url?: string
          price_id_full_live?: string | null
          price_id_full_test?: string | null
          price_id_live?: string | null
          price_id_test?: string | null
          price_id_training_live?: string | null
          price_id_training_test?: string | null
          price_id_transform_live?: string | null
          price_id_transform_test?: string | null
          price_id_yearly_live?: string | null
          price_id_yearly_test?: string | null
          recommendations?: NonNullable<Json>
          referral_coupon_id?: string | null
          show_app_download?: boolean
          show_blog?: boolean
          show_ebooks?: boolean
          show_plan_coach?: boolean
          show_plan_free?: boolean
          show_plan_plus?: boolean
          show_recommendations?: boolean
          social_links?: NonNullable<Json>
          trainer_bio?: string | null
          trainer_name?: string | null
          trainer_photo_url?: string | null
          transformation_slots?: number
          updated_at?: string
          yearly_price_eur?: number | null
        }
        Relationships: []
      }
      site_testimonials: {
        Row: {
          created_at: string
          id: string
          is_12w_transformation: boolean
          name: string
          photo_after_url: string | null
          photo_before_url: string | null
          photo_url: string | null
          result: string
          sort_order: number
          text: string
          updated_at: string
          visible: boolean
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          is_12w_transformation?: boolean
          name: string
          photo_after_url?: string | null
          photo_before_url?: string | null
          photo_url?: string | null
          result?: string
          sort_order?: number
          text: string
          updated_at?: string
          visible?: boolean
        }
        Update: {
          created_at?: string
          id?: string
          is_12w_transformation?: boolean
          name?: string
          photo_after_url?: string | null
          photo_before_url?: string | null
          photo_url?: string | null
          result?: string
          sort_order?: number
          text?: string
          updated_at?: string
          visible?: boolean
        }
        Relationships: []
      }
      suppressed_emails: {
        Row: {
          created_at: string
          email: string
          id: string
          metadata: Json | null
          reason: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          id?: string
          metadata?: Json | null
          reason: string
        }
        Update: {
          created_at?: string
          email?: string
          id?: string
          metadata?: Json | null
          reason?: string
        }
        Relationships: []
      }
      trainer_assignments: {
        Row: {
          assigned_at: string
          assigned_by: string | null
          id: string
          relationship_type: string
          status: string
          trainer_id: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          assigned_at?: string
          assigned_by?: string | null
          id?: string
          relationship_type?: string
          status?: string
          trainer_id: string
          user_id: string
        }
        Update: {
          assigned_at?: string
          assigned_by?: string | null
          id?: string
          relationship_type?: string
          status?: string
          trainer_id?: string
          user_id?: string
        }
        Relationships: []
      }
      trainer_certificates: {
        Row: {
          created_at: string
          file_path: string
          id: string
          issuer: string
          title: string
          trainer_profile_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          file_path: string
          id?: string
          issuer: string
          title: string
          trainer_profile_id: string
        }
        Update: {
          created_at?: string
          file_path?: string
          id?: string
          issuer?: string
          title?: string
          trainer_profile_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "trainer_certificates_trainer_profile_id_fkey"
            columns: ["trainer_profile_id"]
            isOneToOne: false
            referencedRelation: "trainer_profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "trainer_certificates_trainer_profile_id_fkey"
            columns: ["trainer_profile_id"]
            isOneToOne: false
            referencedRelation: "trainer_profiles_public"
            referencedColumns: ["id"]
          },
        ]
      }
      trainer_invitations: {
        Row: {
          created_at: string
          email: string
          expires_at: string
          id: string
          status: string
          token: string
          trainer_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          email: string
          expires_at?: string
          id?: string
          status?: string
          token?: string
          trainer_id: string
        }
        Update: {
          created_at?: string
          email?: string
          expires_at?: string
          id?: string
          status?: string
          token?: string
          trainer_id?: string
        }
        Relationships: []
      }
      trainer_profiles: {
        Row: {
          bio: string
          created_at: string
          display_name: string
          headline: string
          id: string
          photo_url: string
          sort_order: number
          specialty: string
          updated_at: string
          user_id: string
          visible: boolean
        }
        ComputedFields: never
        Insert: {
          bio?: string
          created_at?: string
          display_name?: string
          headline?: string
          id?: string
          photo_url?: string
          sort_order?: number
          specialty?: string
          updated_at?: string
          user_id: string
          visible?: boolean
        }
        Update: {
          bio?: string
          created_at?: string
          display_name?: string
          headline?: string
          id?: string
          photo_url?: string
          sort_order?: number
          specialty?: string
          updated_at?: string
          user_id?: string
          visible?: boolean
        }
        Relationships: []
      }
      training_plan: {
        Row: {
          active_routine_id: string | null
          created_at: string
          id: string
          routines_json: NonNullable<Json>
          updated_at: string | null
          user_id: string
          workouts_json: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          active_routine_id?: string | null
          created_at?: string
          id?: string
          routines_json?: NonNullable<Json>
          updated_at?: string | null
          user_id: string
          workouts_json: NonNullable<Json>
        }
        Update: {
          active_routine_id?: string | null
          created_at?: string
          id?: string
          routines_json?: NonNullable<Json>
          updated_at?: string | null
          user_id?: string
          workouts_json?: NonNullable<Json>
        }
        Relationships: []
      }
      training_rules: {
        Row: {
          created_at: string
          id: string
          max_consecutive_high_fatigue: number
          max_heavy_hinges: number
          max_p2_exercises: number
          max_p3_exercises: number
          max_pattern_repeats: number
          max_sets_per_session: number
          min_sets_per_session: number
          push_pull_max_diff: number
          recovery_hours: NonNullable<Json>
          reps_fuerza: string
          reps_hipertrofia: string
          reps_isometrico: string
          reps_resistencia: string
          required_patterns: NonNullable<Json>
          rest_fuerza: string
          rest_hipertrofia: string
          rest_isometrico: string
          rest_resistencia: string
          series_p1_max: number
          series_p1_min: number
          series_p2_max: number
          series_p2_min: number
          series_p3_max: number
          series_p3_min: number
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          max_consecutive_high_fatigue?: number
          max_heavy_hinges?: number
          max_p2_exercises?: number
          max_p3_exercises?: number
          max_pattern_repeats?: number
          max_sets_per_session?: number
          min_sets_per_session?: number
          push_pull_max_diff?: number
          recovery_hours?: NonNullable<Json>
          reps_fuerza?: string
          reps_hipertrofia?: string
          reps_isometrico?: string
          reps_resistencia?: string
          required_patterns?: NonNullable<Json>
          rest_fuerza?: string
          rest_hipertrofia?: string
          rest_isometrico?: string
          rest_resistencia?: string
          series_p1_max?: number
          series_p1_min?: number
          series_p2_max?: number
          series_p2_min?: number
          series_p3_max?: number
          series_p3_min?: number
          updated_at?: string
        }
        Update: {
          created_at?: string
          id?: string
          max_consecutive_high_fatigue?: number
          max_heavy_hinges?: number
          max_p2_exercises?: number
          max_p3_exercises?: number
          max_pattern_repeats?: number
          max_sets_per_session?: number
          min_sets_per_session?: number
          push_pull_max_diff?: number
          recovery_hours?: NonNullable<Json>
          reps_fuerza?: string
          reps_hipertrofia?: string
          reps_isometrico?: string
          reps_resistencia?: string
          required_patterns?: NonNullable<Json>
          rest_fuerza?: string
          rest_hipertrofia?: string
          rest_isometrico?: string
          rest_resistencia?: string
          series_p1_max?: number
          series_p1_min?: number
          series_p2_max?: number
          series_p2_min?: number
          series_p3_max?: number
          series_p3_min?: number
          updated_at?: string
        }
        Relationships: []
      }
      training_schedule_overrides: {
        Row: {
          admin_note: string | null
          created_at: string
          day_label: string
          duration_min: number
          id: string
          new_day_of_week: number
          start_hour: number
          start_minute: number
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          admin_note?: string | null
          created_at?: string
          day_label: string
          duration_min?: number
          id?: string
          new_day_of_week: number
          start_hour?: number
          start_minute?: number
          updated_at?: string
          user_id: string
        }
        Update: {
          admin_note?: string | null
          created_at?: string
          day_label?: string
          duration_min?: number
          id?: string
          new_day_of_week?: number
          start_hour?: number
          start_minute?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      user_acquisition: {
        Row: {
          campaign: string | null
          created_at: string
          landing_path: string | null
          medium: string | null
          source: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          campaign?: string | null
          created_at?: string
          landing_path?: string | null
          medium?: string | null
          source?: string | null
          user_id: string
        }
        Update: {
          campaign?: string | null
          created_at?: string
          landing_path?: string | null
          medium?: string | null
          source?: string | null
          user_id?: string
        }
        Relationships: []
      }
      user_blocks: {
        Row: {
          blocked: string
          blocker: string
          created_at: string
        }
        ComputedFields: never
        Insert: {
          blocked: string
          blocker: string
          created_at?: string
        }
        Update: {
          blocked?: string
          blocker?: string
          created_at?: string
        }
        Relationships: []
      }
      user_challenges: {
        Row: {
          items: NonNullable<Json>
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          items?: NonNullable<Json>
          updated_at?: string
          user_id: string
        }
        Update: {
          items?: NonNullable<Json>
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      user_consents: {
        Row: {
          consent_type: string
          created_at: string
          document_version: string | null
          granted: boolean
          id: string
          ip_address: string | null
          metadata: Json | null
          user_agent: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          consent_type: string
          created_at?: string
          document_version?: string | null
          granted: boolean
          id?: string
          ip_address?: string | null
          metadata?: Json | null
          user_agent?: string | null
          user_id: string
        }
        Update: {
          consent_type?: string
          created_at?: string
          document_version?: string | null
          granted?: boolean
          id?: string
          ip_address?: string | null
          metadata?: Json | null
          user_agent?: string | null
          user_id?: string
        }
        Relationships: []
      }
      user_feedback: {
        Row: {
          chat_message: string | null
          created_at: string
          id: string
          kind: string
          message: string
          read_at: string | null
          reason: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          chat_message?: string | null
          created_at?: string
          id?: string
          kind: string
          message?: string
          read_at?: string | null
          reason?: string | null
          user_id: string
        }
        Update: {
          chat_message?: string | null
          created_at?: string
          id?: string
          kind?: string
          message?: string
          read_at?: string | null
          reason?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "user_feedback_chat_message_fkey"
            columns: ["chat_message"]
            isOneToOne: false
            referencedRelation: "group_messages"
            referencedColumns: ["id"]
          },
        ]
      }
      user_roles: {
        Row: {
          id: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        ComputedFields: never
        Insert: {
          id?: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        Update: {
          id?: string
          role?: Database["public"]["Enums"]["app_role"]
          user_id?: string
        }
        Relationships: []
      }
      user_schedule: {
        Row: {
          busy_blocks: NonNullable<Json>
          created_at: string
          gym_slots: NonNullable<Json>
          id: string
          meal_duration_min: number
          meal_times: NonNullable<Json>
          updated_at: string
          user_id: string
          weekly_reminders: NonNullable<Json>
        }
        ComputedFields: never
        Insert: {
          busy_blocks?: NonNullable<Json>
          created_at?: string
          gym_slots?: NonNullable<Json>
          id?: string
          meal_duration_min?: number
          meal_times?: NonNullable<Json>
          updated_at?: string
          user_id: string
          weekly_reminders?: NonNullable<Json>
        }
        Update: {
          busy_blocks?: NonNullable<Json>
          created_at?: string
          gym_slots?: NonNullable<Json>
          id?: string
          meal_duration_min?: number
          meal_times?: NonNullable<Json>
          updated_at?: string
          user_id?: string
          weekly_reminders?: NonNullable<Json>
        }
        Relationships: []
      }
      usernames: {
        Row: {
          user_id: string
          username: string
        }
        ComputedFields: never
        Insert: {
          user_id: string
          username: string
        }
        Update: {
          user_id?: string
          username?: string
        }
        Relationships: []
      }
      weight_logs: {
        Row: {
          created_at: string
          id: string
          logged_at: string
          user_id: string
          weight: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          logged_at?: string
          user_id: string
          weight: number
        }
        Update: {
          created_at?: string
          id?: string
          logged_at?: string
          user_id?: string
          weight?: number
        }
        Relationships: []
      }
      workout_logs: {
        Row: {
          created_at: string
          day_label: string
          exercise_name: string
          id: string
          logged_at: string
          rpe: number | null
          sets_completed: NonNullable<Json>
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          day_label: string
          exercise_name: string
          id?: string
          logged_at?: string
          rpe?: number | null
          sets_completed?: NonNullable<Json>
          user_id: string
        }
        Update: {
          created_at?: string
          day_label?: string
          exercise_name?: string
          id?: string
          logged_at?: string
          rpe?: number | null
          sets_completed?: NonNullable<Json>
          user_id?: string
        }
        Relationships: []
      }
    }
    Views: {
      google_calendar_connections: {
        Row: {
          calendar_id: string | null
          created_at: string | null
          expiry_at: string | null
          id: string | null
          last_sync_at: string | null
          scope: string | null
          updated_at: string | null
          user_id: string | null
        }
        ComputedFields: never
        Insert: {
          calendar_id?: string | null
          created_at?: string | null
          expiry_at?: string | null
          id?: string | null
          last_sync_at?: string | null
          scope?: string | null
          updated_at?: string | null
          user_id?: string | null
        }
        Update: {
          calendar_id?: string | null
          created_at?: string | null
          expiry_at?: string | null
          id?: string | null
          last_sync_at?: string | null
          scope?: string | null
          updated_at?: string | null
          user_id?: string | null
        }
        Relationships: []
      }
      trainer_profiles_public: {
        Row: {
          bio: string | null
          display_name: string | null
          headline: string | null
          id: string | null
          photo_url: string | null
          sort_order: number | null
          specialty: string | null
          visible: boolean | null
        }
        ComputedFields: never
        Insert: {
          bio?: string | null
          display_name?: string | null
          headline?: string | null
          id?: string | null
          photo_url?: string | null
          sort_order?: number | null
          specialty?: string | null
          visible?: boolean | null
        }
        Update: {
          bio?: string | null
          display_name?: string | null
          headline?: string | null
          id?: string | null
          photo_url?: string | null
          sort_order?: number | null
          specialty?: string | null
          visible?: boolean | null
        }
        Relationships: []
      }
    }
    Functions: {
      accept_shared_routine: {
        Args: { _id: string; _key: string }
        Returns: undefined
      }
      accept_trainer_invitation: { Args: { _token: string }; Returns: string }
      acquisition_channel: { Args: { _source: string }; Returns: string }
      acquisition_clean: {
        Args: { _max?: number; _value: string }
        Returns: string
      }
      acquisition_cohort: {
        Args: { _from: string; _to: string }
        Returns: {
          active_week2: boolean
          campaign: string
          channel: string
          email: string
          first_workout: string
          landing_path: string
          last_workout: string
          medium: string
          name: string
          paid: boolean
          scanned: boolean
          signup_at: string
          source: string
          user_id: string
          week2_eligible: boolean
        }[]
      }
      acquisition_stage: {
        Args: {
          _active_week2: boolean
          _first_workout: string
          _paid: boolean
          _scanned: boolean
          _week2_eligible: boolean
        }
        Returns: string
      }
      activate_test_plus: { Args: Record<PropertyKey, never>; Returns: boolean }
      add_friend: { Args: { p_code: string }; Returns: boolean }
      admin_acquisition_campaigns: {
        Args: { _from: string; _to: string }
        Returns: Json
      }
      admin_acquisition_funnel: {
        Args: { _from: string; _to: string }
        Returns: Json
      }
      admin_acquisition_users: {
        Args: {
          _channel?: string
          _from: string
          _limit?: number
          _offset?: number
          _stage?: string
          _to: string
        }
        Returns: Json
      }
      admin_assign_user_to_trainer: {
        Args: { _email: string; _trainer_id: string }
        Returns: string
      }
      admin_list_trainer_users: {
        Args: { _trainer_id: string }
        Returns: {
          assigned_at: string
          avatar_url: string
          email: string
          name: string
          user_id: string
        }[]
      }
      admin_reset_acquisition_events: {
        Args: Record<PropertyKey, never>
        Returns: number
      }
      admin_unassign_user_from_trainer: {
        Args: { _trainer_id: string; _user_id: string }
        Returns: undefined
      }
      answer_friend_request: {
        Args: { p_accept: boolean; p_from: string }
        Returns: boolean
      }
      answer_group_invite: {
        Args: { p_accept: boolean; p_group: string }
        Returns: boolean
      }
      are_blocked: { Args: { _a: string; _b: string }; Returns: boolean }
      block_user: { Args: { p_on?: boolean; p_user: string }; Returns: boolean }
      cancel_test_plus: { Args: Record<PropertyKey, never>; Returns: boolean }
      check_launch: { Args: { p_apple?: boolean }; Returns: Json }
      cheer_workout: {
        Args: { p_id: string; p_on?: boolean }
        Returns: boolean
      }
      claim_acquisition: {
        Args: {
          _campaign?: string
          _landing?: string
          _medium?: string
          _source?: string
        }
        Returns: undefined
      }
      claim_friend_routine: {
        Args: { p_friend: string; p_key: string }
        Returns: string
      }
      claim_routine_link: { Args: { _code: string }; Returns: string }
      clean_chat_text: { Args: { _text: string }; Returns: string }
      clean_routine_days: {
        Args: { _days: Json; _name: string }
        Returns: Json
      }
      create_friend_group: {
        Args: {
          p_description?: string
          p_friends: string[]
          p_name: string
          p_photo?: string
        }
        Returns: string
      }
      create_routine_link: {
        Args: { _cover?: string; _days: Json; _name: string }
        Returns: string
      }
      delete_group_message: { Args: { p_id: string }; Returns: boolean }
      dismiss_shared_routine: { Args: { _id: string }; Returns: undefined }
      exercise_name_key: { Args: { _name: string }; Returns: string }
      friend_groups_all: {
        Args: { p_today?: string }
        Returns: {
          description: string
          from_name: string
          id: string
          joined: boolean
          mine: boolean
          name: string
          pending: Json
          people: Json
          photo_url: string
          size: number
          waiting: Json
        }[]
      }
      friend_ranking_all: {
        Args: { p_today?: string }
        Returns: {
          is_me: boolean
          name: string
          user_id: string
          workouts: number
        }[]
      }
      get_apk_download_enabled: {
        Args: Record<PropertyKey, never>
        Returns: boolean
      }
      get_brand_photos_public: {
        Args: Record<PropertyKey, never>
        Returns: {
          id: string
          image_url: string
        }[]
      }
      get_consumer_plans_public: {
        Args: Record<PropertyKey, never>
        Returns: {
          accepting_new_subscriptions: boolean
          billing_interval: string
          cta: string
          currency: string
          description: string
          features: Json
          key: string
          name: string
          not_included: Json
          price: number
          sort_order: number
          tagline: string
          trial_days: number
        }[]
      }
      get_contact_phone_public: {
        Args: Record<PropertyKey, never>
        Returns: string
      }
      get_founder_public: {
        Args: Record<PropertyKey, never>
        Returns: {
          avatar_url: string
          name: string
        }[]
      }
      get_free_campaign: { Args: Record<PropertyKey, never>; Returns: boolean }
      get_friend_code: { Args: Record<PropertyKey, never>; Returns: string }
      get_friend_faces: {
        Args: Record<PropertyKey, never>
        Returns: {
          avatar_url: string
          friend_id: string
          is_me: boolean
          name: string
          visible: boolean
        }[]
      }
      get_friend_muscle_levels: { Args: { p_friend: string }; Returns: Json }
      get_friend_ranking: {
        Args: { p_today?: string }
        Returns: {
          is_me: boolean
          name: string
          user_id: string
          workouts: number
        }[]
      }
      get_friend_showcase: { Args: { p_friend: string }; Returns: Json }
      get_friends: {
        Args: { p_today?: string }
        Returns: {
          friend_id: string
          name: string
          shared_weeks: number
          trained_this_week: boolean
        }[]
      }
      get_my_consumer_plan: {
        Args: Record<PropertyKey, never>
        Returns: {
          coach_assigned: boolean
          plan: string
        }[]
      }
      get_my_trainer: {
        Args: Record<PropertyKey, never>
        Returns: {
          email: string
          headline: string
          name: string
          photo_url: string
          trainer_id: string
        }[]
      }
      get_payment_mode: { Args: Record<PropertyKey, never>; Returns: string }
      get_plan_visibility: {
        Args: Record<PropertyKey, never>
        Returns: {
          show_plan_coach: boolean
          show_plan_free: boolean
          show_plan_plus: boolean
        }[]
      }
      get_public_settings: {
        Args: Record<PropertyKey, never>
        Returns: {
          app_store_url: string
          booking_url: string
          contact_email: string
          ebooks: Json
          guide_ebook_url: string
          hero_video_poster_url: string
          hero_video_url: string
          landing_ebooks_count: number
          landing_recommendations_count: number
          mac_app_store_url: string
          play_store_url: string
          recommendations: Json
          show_app_download: boolean
          show_blog: boolean
          show_ebooks: boolean
          show_recommendations: boolean
          trainer_bio: string
          trainer_name: string
          trainer_photo_url: string
          transformation_slots: number
          yearly_price_eur: number
        }[]
      }
      get_public_stats: {
        Args: Record<PropertyKey, never>
        Returns: {
          active_count: number
          paid_count: number
        }[]
      }
      get_routine_link: {
        Args: { _code: string }
        Returns: {
          cover_url: string
          days: Json
          from_name: string
          name: string
        }[]
      }
      get_routine_rules: { Args: Record<PropertyKey, never>; Returns: Json }
      get_social_links_public: {
        Args: Record<PropertyKey, never>
        Returns: Json
      }
      get_trainer_assigned_profiles: {
        Args: Record<PropertyKey, never>
        Returns: {
          avatar_url: string
          created_at: string
          email: string
          id: string
          name: string
          payment_status: string
          plan_status: string
          referral_code: string
          referred_by: string
          stripe_payment_id: string
          subscription_end: string
          subscription_status: string
          subscription_tier: string
          travel_equipment: string
          travel_mode_until: string
          updated_at: string
          user_id: string
        }[]
      }
      get_trainer_plan_public: {
        Args: Record<PropertyKey, never>
        Returns: {
          accepting_new_subscriptions: boolean
          billing_interval: string
          currency: string
          description: string
          features: Json
          max_clients: number
          name: string
          price: number
        }[]
      }
      group_chat: {
        Args: { p_before?: string; p_group: string }
        Returns: Json
      }
      group_image: { Args: { p_id: string; p_page?: number }; Returns: string }
      group_messages_left: { Args: { p_ids: string[] }; Returns: string[] }
      group_muscle_levels: {
        Args: { p_group: string }
        Returns: {
          levels: Json
          user_id: string
        }[]
      }
      group_name_of: { Args: { _user: string }; Returns: string }
      has_active_nutrition_access: {
        Args: { _user_id: string }
        Returns: boolean
      }
      has_human_coach_access: { Args: { _user_id: string }; Returns: boolean }
      has_role: {
        Args: {
          _role: Database["public"]["Enums"]["app_role"]
          _user_id: string
        }
        Returns: boolean
      }
      has_social_plus: { Args: Record<PropertyKey, never>; Returns: boolean }
      in_group: { Args: { _group: string }; Returns: boolean }
      invite_to_group: {
        Args: { p_friends: string[]; p_group: string }
        Returns: boolean
      }
      is_group_admin: { Args: { _group: string }; Returns: boolean }
      is_trainer_of: {
        Args: { _trainer_id: string; _user_id: string }
        Returns: boolean
      }
      keep_group_routine: {
        Args: { p_id: string; p_key: string }
        Returns: boolean
      }
      leave_friend_group: {
        Args: { p_group: string; p_user?: string }
        Returns: boolean
      }
      leave_shared_routine: { Args: { _key: string }; Returns: undefined }
      mute_group: { Args: { p_group: string; p_on: boolean }; Returns: boolean }
      my_blocks: {
        Args: Record<PropertyKey, never>
        Returns: {
          name: string
          user_id: string
        }[]
      }
      my_community_routines: { Args: Record<PropertyKey, never>; Returns: Json }
      my_friend_groups: {
        Args: { p_today?: string }
        Returns: {
          description: string
          from_name: string
          id: string
          joined: boolean
          mine: boolean
          name: string
          pending: Json
          people: Json
          photo_url: string
          size: number
          waiting: Json
        }[]
      }
      my_friend_requests: {
        Args: Record<PropertyKey, never>
        Returns: {
          avatar_url: string
          name: string
          user_id: string
          username: string
        }[]
      }
      my_group_chats: {
        Args: Record<PropertyKey, never>
        Returns: {
          group_id: string
          last_at: string
          last_body: string
          last_kind: string
          last_name: string
          muted: boolean
          name: string
          photo_url: string
          unread: number
        }[]
      }
      my_routine_friends: {
        Args: Record<PropertyKey, never>
        Returns: {
          accepted: boolean
          friend_id: string
          friend_name: string
          received: boolean
          routine_key: string
        }[]
      }
      my_shared_routines: {
        Args: Record<PropertyKey, never>
        Returns: {
          cover_url: string
          days: Json
          from_name: string
          id: string
          name: string
        }[]
      }
      my_showcase: {
        Args: Record<PropertyKey, never>
        Returns: {
          medals_public: boolean
          routines_public: boolean
          workouts_public: boolean
        }[]
      }
      my_username: { Args: Record<PropertyKey, never>; Returns: string }
      nutrition_targets_valid: { Args: { targets: Json }; Returns: boolean }
      own_group_photo: { Args: { _url: string }; Returns: string }
      publish_routine: {
        Args: { _cover?: string; _days: Json; _name: string; _source: string }
        Returns: string
      }
      record_acquisition_event: {
        Args: {
          _campaign?: string
          _kind: string
          _medium?: string
          _source?: string
        }
        Returns: undefined
      }
      remove_friend: { Args: { p_friend: string }; Returns: undefined }
      report_abuse: {
        Args: {
          p_chat?: string
          p_group?: string
          p_message?: string
          p_reason: string
          p_user?: string
        }
        Returns: boolean
      }
      request_friend: { Args: { p_username: string }; Returns: string }
      request_group_friend: {
        Args: { p_group: string; p_user: string }
        Returns: string
      }
      review_routine: {
        Args: { _accept: boolean; _id: string; _note?: string }
        Returns: undefined
      }
      roadmap_set_current: { Args: { target: string }; Returns: undefined }
      routine_author: {
        Args: { _made_by_app: boolean; _print: string }
        Returns: string
      }
      routine_print: { Args: { _days: Json }; Returns: string }
      save_group_routine: { Args: { p_id: string }; Returns: Json }
      sees_group_message: { Args: { _message: string }; Returns: boolean }
      send_feedback: {
        Args: { _kind: string; _message?: string; _reason?: string }
        Returns: boolean
      }
      send_group_image: {
        Args: {
          p_group: string
          p_id: string
          p_image: string
          p_ratio: number
        }
        Returns: string
      }
      send_group_images: {
        Args: {
          p_group: string
          p_id: string
          p_images: string[]
          p_ratio: number
        }
        Returns: string
      }
      send_group_message: {
        Args: { p_body: string; p_group: string; p_id: string }
        Returns: string
      }
      set_group_admin: {
        Args: { p_admin: boolean; p_group: string; p_user: string }
        Returns: boolean
      }
      set_my_medals: { Args: { p_ids: Json }; Returns: undefined }
      set_my_muscle_levels: { Args: { p_levels: Json }; Returns: undefined }
      set_my_showcase: {
        Args: { p_medals: boolean; p_routines: boolean; p_workouts?: boolean }
        Returns: undefined
      }
      set_username: { Args: { p_username: string }; Returns: string }
      share_routine: {
        Args: {
          _cover?: string
          _days: Json
          _friend: string
          _name: string
          _source?: string
        }
        Returns: undefined
      }
      share_routine_with_group: {
        Args: {
          _cover?: string
          _days: Json
          _group: string
          _name: string
          _source?: string
        }
        Returns: number
      }
      showcase_routines: {
        Args: { _user: string }
        Returns: {
          cover_url: string
          days: Json
          key: string
          name: string
        }[]
      }
      social_ranking: {
        Args: { p_group?: string; p_today?: string }
        Returns: Json
      }
      tell_group: {
        Args: { _group: string; _line: string }
        Returns: undefined
      }
      trainer_assign_user_by_email: {
        Args: { _email: string }
        Returns: string
      }
      trainer_plan_enabled: {
        Args: Record<PropertyKey, never>
        Returns: boolean
      }
      trainer_plan_open: { Args: Record<PropertyKey, never>; Returns: boolean }
      trainer_resign: { Args: Record<PropertyKey, never>; Returns: undefined }
      trainer_unassign_user: { Args: { _user_id: string }; Returns: undefined }
      trainer_update_own_profile: {
        Args: { _display_name: string; _photo_url: string; _visible: boolean }
        Returns: undefined
      }
      unpublish_routine: { Args: { _source: string }; Returns: boolean }
      update_friend_group: {
        Args: {
          p_description: string
          p_group: string
          p_name: string
          p_photo?: string
        }
        Returns: boolean
      }
      workout_session_name: {
        Args: { _label: string; _user: string }
        Returns: string
      }
    }
    Enums: {
      app_role: "admin" | "user" | "trainer"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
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
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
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
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {
      app_role: ["admin", "user", "trainer"],
    },
  },
} as const
