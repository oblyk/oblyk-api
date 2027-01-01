# frozen_string_literal: true

module Api
  module V1
    class GuideBookPdfsController < ApiController
      before_action :protected_by_session, only: %i[destroy create update]
      before_action :login?, only: %i[index show]
      before_action :set_guide_book_pdf, only: %i[show update destroy]
      before_action :protected_by_owner, only: %i[destroy update]

      def index
        guide_book_pdfs = GuideBookPdf.includes(:crag, :user, pdf_file_attachment: :blob).where(crag_id: params[:crag_id])
        render json: serializer(GuideBookPdfSerializer, guide_book_pdfs, serializer_options), status: :ok
      end

      def show
        render json: guide_book_pdf_detail, status: :ok
      end

      def create
        @guide_book_pdf = GuideBookPdf.new(guide_book_pdf_params)
        @guide_book_pdf.user = @current_user
        if @guide_book_pdf.save
          render json: guide_book_pdf_detail, status: :ok
        else
          render json: { error: @guide_book_pdf.errors }, status: :unprocessable_content
        end
      end

      def update
        if @guide_book_pdf.update(guide_book_pdf_params)
          render json: guide_book_pdf_detail, status: :ok
        else
          render json: { error: @guide_book_pdf.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @guide_book_pdf.destroy
          render json: {}, status: :ok
        else
          render json: { error: @guide_book_pdf.errors }, status: :unprocessable_content
        end
      end

      private

      def guide_book_pdf_detail
        serializer(GuideBookPdfSerializer, @guide_book_pdf, serializer_options)
      end

      def serializer_options
        { include: %i[crag user], params: { current_user: @current_user } }
      end

      def set_guide_book_pdf
        @guide_book_pdf = GuideBookPdf.find params[:id]
      end

      def protected_by_owner
        return true if @current_user.super_admin?
        return true if @guide_book_pdf.user == @current_user
        forbidden
      end

      def guide_book_pdf_params
        params.require(:guide_book_pdf).permit(
          :name,
          :author,
          :description,
          :publication_year,
          :crag_id,
          :pdf_file
        )
      end
    end
  end
end
