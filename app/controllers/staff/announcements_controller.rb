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
      if @announcement.save
        redirect_to staff_announcements_path, notice: "Announcement saved."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @announcement.update(announcement_params)
        redirect_to staff_announcements_path, notice: "Announcement updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @announcement.destroy!
      redirect_to staff_announcements_path, notice: "Announcement deleted.", status: :see_other
    end

    private
      def set_announcement
        @announcement = Announcement.find(params[:id])
      end

      def announcement_params
        params.expect(announcement: %i[ title body kind published_at ])
      end
  end
end
