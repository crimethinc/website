require 'rails_helper'

RSpec.describe ApplicationController do
  let(:user) { create(:user) }

  controller do
    before_action :authorize, only: [:destroy]
    before_action :set_title

    def index
      signed_in?

      render plain: 'index'
    end

    def new
      render plain: 'new'
    end

    def show
      render plain: 'show'
    end

    def edit
      render plain: 'edit'
    end

    def destroy
      render plain: 'authorized'
    end

    def set_title
      @title = params[:title]
    end
  end

  describe '#signed_in?' do
    after do
      Current.user = nil
    end

    context 'when user is signed in' do
      before do
        session[:user_id] = user.id
        get :index
      end

      it { is_expected.to be_signed_in }
    end

    context 'when user is not signed in' do
      before { get :index }

      it { is_expected.not_to be_signed_in }
    end
  end

  # FIXME: `authorize` should be tested in a AdminController requests spec
  describe '#authorize' do
    subject { response }

    context 'when the user is signed in' do
      before do
        session[:user_id] = user.id
        get :destroy, params: { id: user.id }
      end

      it { is_expected.to have_http_status(:ok) }
    end

    context 'when the user is not signed in' do
      before { get :destroy, params: { id: user.id } }

      it { is_expected.to have_http_status(:found) }
    end
  end

  describe '#check_for_redirection' do
    it 'redirects temporarily when present' do
      Redirect.create(source_path: '/anonymous', target_path: 'http://example.com', temporary: true)

      get :index

      expect(response).to have_http_status(:found)
    end

    it 'redirects permanently when present' do
      Redirect.create(source_path: '/anonymous', target_path: 'http://example.com', temporary: false)

      get :index

      expect(response).to have_http_status(:moved_permanently)
    end
  end

  describe '#strip_file_extension' do
    it 'strips .html' do
      get :index, format: 'html'

      expect(response).to have_http_status(:found)
    end
  end

  # describe '#current_resource_name' do
  #   # TODO: migrate this spec from admin_helper_spec to application_controller_spec
  #   before { expect(helper.request).to receive(:path) { 'admin/things/id' } }
  #
  #   subject { helper.current_resource_name }
  #
  #   it { is_expected.to eq('Thing') }
  # end
end
