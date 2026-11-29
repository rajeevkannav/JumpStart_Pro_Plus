# /staff/announcements — staff write the app-wide "What's New" feed. Gated on
# the global staff flag (RequireStaff): everyone else gets a 404 on every
# action, so neither the page nor any draft is revealed.
module Staff
  class AnnouncementsController < ApplicationController
    require_staff
    before_action :set_announcement, only: %i[ edit update destroy ]

    def index
      # PostgreSQL sorts NULLs first on DESC, so drafts lead the list.
      @announcements = Announcement.order(published_at: :desc, id: :desc)
    end

    def new
      @announcement = Announcement.new(kind: "new")
    end

    def create
      @announcement = Announcement.new(announcement_params)
      if save_with_audit("announcement.create")
        redirect_to staff_announcements_path, notice: t("flashes.staff.announcements.created")
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @announcement.assign_attributes(announcement_params)
      if save_with_audit("announcement.update", changed: @announcement.changed)
        redirect_to staff_announcements_path, notice: t("flashes.staff.announcements.updated")
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      Announcement.transaction do
        @announcement.destroy!
        record_staff_audit!("announcement.destroy", target: @announcement, metadata: { title: @announcement.title })
      end
      redirect_to staff_announcements_path, notice: t("flashes.staff.announcements.deleted"), status: :see_other
    end

    private
      def set_announcement
        @announcement = Announcement.find(params[:id])
      end

      # Saves @announcement and records +action+ in one transaction, so a
      # change is never kept without its audit entry.
      def save_with_audit(action, **metadata)
        Announcement.transaction do
          saved = @announcement.save
          record_staff_audit!(action, target: @announcement, metadata: { title: @announcement.title, **metadata }) if saved
          saved
        end
      end

      def announcement_params
        params.expect(announcement: %i[ title body kind published_at ])
      end
  end
end
