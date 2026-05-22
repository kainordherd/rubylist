admin_email = ENV["ADMIN_EMAIL"].to_s.strip.downcase

if admin_email.present?
  user = User.find_or_create_by!(email: admin_email)
  user.update!(role: :admin, status: :active)
  OperationLog.record!(
    component: "seeds",
    message: "admin user ensured",
    metadata: { email: admin_email }
  )
end
