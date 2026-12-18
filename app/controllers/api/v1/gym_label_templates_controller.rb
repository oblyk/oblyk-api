# frozen_string_literal: true

module Api
  module V1
    class GymLabelTemplatesController < ApiController
      include Gymable

      before_action :set_gym_label_template, only: %i[show copy print print_pdf update destroy archived unarchived]
      before_action -> { can? GymRole::MANAGE_SPACE }, except: %i[index show]

      def index
        gym_label_templates = case params.fetch(:with_archived, "false")
                              when "true"
                                @gym.gym_label_templates
                              else
                                @gym.gym_label_templates.unarchived
                              end
        render json: gym_label_templates.order(:archived_at, :name).map(&:summary_to_json), status: :ok
      end

      def show
        render json: @gym_label_template.detail_to_json, status: :ok
      end

      def model
        render json: {
          label_direction: "one_by_row",
          layout_options: GymLabelTemplate.default_layout_options,
          footer_options: GymLabelTemplate.default_footer_options,
          header_options: GymLabelTemplate.default_header_options,
          label_options: GymLabelTemplate.default_label_options,
          border_style: {
            'border-color': "#BEBEBE",
            'border-width': "0.3mm",
            'border-style': "solid",
            'border-radius': "3mm"
          },
          font_family: "lato",
          qr_code_position: "none",
          label_arrangement: "rectangular_horizontal",
          grade_style: "tag_and_hold",
          display_points: false,
          display_openers: true,
          display_opened_at: true,
          display_name: true,
          display_description: false,
          display_anchor: false,
          display_climbing_style: true,
          display_grade: true,
          display_tag_and_hold: true,
          page_format: "A4",
          page_direction: "portrait"
        }, status: :ok
      end

      def copy
        gym_label_template = GymLabelTemplate.new(@gym_label_template.attributes.except("id", "created_at", "updated_at", "archived_at"))
        gym_label_template.name = "#{@gym_label_template.name} - copie"
        gym_label_template.save
        render json: gym_label_template.detail_to_json, status: :ok
      end

      def print
        pages = GymLabelPdf::PagesBuilder.new(
          gym: @gym,
          gym_label_template: @gym_label_template,
          **print_options
        ).pages

        render json: {
          gym_label_template: @gym_label_template.detail_to_json,
          pages: pages,
          gym: @gym.detail_to_json
        }, status: :ok
      end

      def print_pdf
        pages = GymLabelPdf::PagesBuilder.new(
          gym: @gym,
          gym_label_template: @gym_label_template,
          **print_options
        ).pages
        return render json: { error: { routes: [ "is_mandatory" ] } }, status: :unprocessable_content if pages.empty?

        pdf = GymLabelPdf::Document.new(
          gym: @gym,
          gym_label_template: @gym_label_template,
          pages: pages,
          page_format: params[:page_format],
          page_direction: params[:page_direction],
          construction_line: params[:construction_line] == "true"
        ).render

        filename = "Étiquettes - #{params[:reference].presence || @gym_label_template.name} - #{I18n.l(Date.current, format: :iso)} - #{@gym.name}.pdf"
        response.headers["X-Filename"] = filename
        send_data pdf, filename: filename, type: "application/pdf", disposition: "inline"
      rescue GymLabelPdf::Document::InvalidPageSetup => e
        render json: { error: { e.message => [ "is_mandatory" ] } }, status: :unprocessable_content
      end

      def create
        @gym_label_template = GymLabelTemplate.new(gym_label_template_params)
        @gym_label_template.gym = @gym

        if @gym_label_template.save
          render json: @gym_label_template.detail_to_json, status: :ok
        else
          render json: { error: @gym_label_template.errors }, status: :unprocessable_content
        end
      end

      def update
        if @gym_label_template.update(gym_label_template_params)
          render json: @gym_label_template.detail_to_json, status: :ok
        else
          render json: { error: @gym_label_template.errors }, status: :unprocessable_content
        end
      end

      def destroy
        @gym_label_template.destroy
        head :no_content
      end

      def archived
        if @gym_label_template.archive!
          render json: @gym_label_template.detail_to_json, status: :ok
        else
          render json: { error: @gym_label_template.errors }, status: :unprocessable_content
        end
      end

      def unarchived
        if @gym_label_template.unarchive!
          render json: @gym_label_template.detail_to_json, status: :ok
        else
          render json: { error: @gym_label_template.errors }, status: :unprocessable_content
        end
      end

      private

      def set_gym_label_template
        @gym_label_template = @gym.gym_label_templates.find params[:id]
      end

      def gym_label_template_params
        params.require(:gym_label_template).permit(
          :name,
          :label_direction,
          :font_family,
          :qr_code_position,
          :label_arrangement,
          :grade_style,
          :display_points,
          :display_openers,
          :display_opened_at,
          :display_name,
          :display_description,
          :display_anchor,
          :display_climbing_style,
          :display_grade,
          :display_tag_and_hold,
          :page_format,
          :page_direction,
          footer_options: [
            :display,
            :height,
            :border,
            :margin_x,
            {
              left: %i[display type],
              right: %i[display type],
              center_top: %i[body text_align color font_size],
              center_bottom: %i[body text_align color font_size]
            }
          ],
          label_options: [
            {
              grade: %i[width font_size font_family text_transform],
              visual: %i[width],
              information: %i[font_size font_family],
              rectangular_horizontal: %i[height],
              rectangular_vertical: [
                {
                  top: %i[height vertical_align],
                  bottom: %i[height]
                }
              ]
            }
          ],
          header_options: [
            :display,
            :height,
            :margin_x,
            {
              left: %i[display type],
              right: %i[display type],
              center: %i[body text_align color font_size]
            }
          ],
          layout_options: %i[page_margin align_items row_gap column_gap],
          border_style: %i[border-style border-color border-width border-radius]
        )
      end

      def print_options
        {
          sector_id: params[:sector_id],
          route_ids: params[:route_ids],
          preview_routes_set: params[:preview_routes_set],
          group_by: params[:group_by],
          sort_by: params[:sort_by],
          sort_direction: params[:sort_direction],
          reference: params[:reference],
          routes_by_page: params[:routes_by_page]
        }
      end
    end
  end
end
