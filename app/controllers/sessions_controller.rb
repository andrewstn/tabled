class SessionsController < ApplicationController
  skip_before_action :require_authentication, only: %i[new create demo]
  helper_method :demo_membership

  def new
    redirect_to root_path if authenticated?
  end

  def create
    user = User.authenticate_by(email_address: params[:email_address], password: params[:password])

    if user && !user.demo_account?
      return_to = session[:return_to_after_authenticating]
      start_new_session_for(user)
      redirect_to return_to || root_path, notice: "Signed in as #{user.name}."
    else
      flash.now[:alert] = "That email and password did not match."
      render :new, status: :unprocessable_entity
    end
  end

  def demo
    return redirect_to root_path if authenticated?

    membership = demo_membership
    unless membership
      return redirect_to new_session_path, alert: "The demo workspace is currently unavailable."
    end

    start_new_session_for(membership.user)
    redirect_to organization_path(membership.organization)
  end

  def destroy
    terminate_session
    redirect_to new_session_path, notice: "You’re signed out."
  end

  private

  def demo_membership
    Membership.owner.joins(:organization, :user)
      .merge(Organization.active.where(slug: "buckeye-film-society"))
      .find_by(users: { demo_account: true })
  end
end
