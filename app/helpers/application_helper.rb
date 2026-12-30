module ApplicationHelper
  def current_semester_label(date = Date.current)
    term = case date.month
    when 1..5 then "Spring"
    when 6..7 then "Summer"
    else "Fall"
    end

    "#{term} #{date.year}"
  end

  def organization_semester_label(organization, for_form: false)
    saved_label = organization.current_semester_label
    return saved_label if organization.archived?
    return current_semester_label if public_demo_mode?
    return saved_label if saved_label.present? && !seeded_portfolio_label?(organization)

    # Show the automatic term as the placeholder so saving other settings
    # does not turn today's calendar label into a permanent override.
    current_semester_label unless for_form
  end

  def event_date_label(time)
    time.strftime("%A, %B %-d, %Y")
  end

  def event_time_label(time)
    time.strftime("%A, %B %-d, %Y at %-I:%M %p")
  end

  def pagination_url(page, anchor: nil)
    url_options = request.path_parameters.merge(request.query_parameters).merge(page: page)
    url_options[:anchor] = anchor if anchor.present?
    url_for(url_options)
  end

  private

  def seeded_portfolio_label?(organization)
    return false unless Rails.env.local?

    metadata = organization.activity_log_entries.where(action: "organization.created", subject: organization).pick(:metadata)
    return false unless metadata&.dig("portfolio_seed_v1", "organizations") == [ organization.id ]

    # Older portfolios only recorded the inventory. Respect any subsequent edits.
    return organization.created_at == organization.updated_at unless metadata.key?("seeded_semester_label")

    return false unless organization.current_semester_label == metadata["seeded_semester_label"]

    # An owner can deliberately enter the same text the seed originally used.
    organization.activity_log_entries.where(action: "settings.updated")
      .where("metadata @> ?", { changed_fields: [ "current_semester_label" ] }.to_json).none?
  end
end
