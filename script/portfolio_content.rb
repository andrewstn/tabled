module PortfolioContent
  # Days before the snapshot are also the membership start dates. The
  # founding officers joined as members before taking on their current roles.
  ROSTER = [
    [ "Maya Desai", "mdesai", 123, :officer ],
    [ "Elliot Park", "elliot.park", 122, :officer ],
    [ "Simone Brooks", "simoneb", 121, :officer ],
    [ "Ben Kline", "ben.k", 121, :coordinator ],
    [ "Rosa Martínez", "rosam", 120, :coordinator ],
    [ "Imani Bell", "imani.bell", 118 ],
    [ "Jack O’Neill", "joneill", 118 ],
    [ "Amina Farah", "amina.f", 117 ],
    [ "Graham Ellis", "gellis", 117 ],
    [ "Nora Whitaker", "noraw", 116 ],
    [ "Isaac Mensah", "isaac.m", 116 ],
    [ "Clara Wu", "clarawu", 116 ],
    [ "Jonah Feld", "jfeld", 115 ],
    [ "Dev Shah", "dev.shah", 115 ],
    [ "Miles Patterson", "milesp", 114 ],
    [ "Liv Moreno", "liv.moreno", 114 ],
    [ "Cameron Price", "camprice", 113 ],
    [ "Avery Nguyen", "avery.n", 112 ],
    [ "Dani Torres", "dtorres", 111 ],
    [ "Hannah Rizzo", "hannah.r", 109 ],
    [ "Cole Bennett", "cbennett", 108 ],
    [ "Sofia Haddad", "sofia.h", 105 ],
    [ "Tess Morgan", "tessm", 102 ],
    [ "Malik Foster", "malik.f", 97 ],
    [ "Jules Kim", "jules.kim", 91 ],
    [ "Natalie Ortiz", "nortiz", 82 ],
    [ "Diego Alvarez", "diego.a", 65 ],
    [ "June Wallace", "junew", 53 ],
    [ "Caleb Reed", "caleb.reed", 42 ],
    [ "Anika Rao", "arao", 27 ],
    [ "Wes Porter", "wes.porter", 19 ],
    [ "Mae Sullivan", "maes", 9 ],
    [ "Tristan Cole", "tcole", 3 ]
  ].freeze

  INVITES = %w[kira.holt@example.net samir.k@example.org lydiachen@example.com].freeze

  private

  def roster!
    addresses = ROSTER.map { |_, handle| "#{handle}@example.org" } + INVITES + [ @email, @club.contact_email ]
    unless addresses.uniq == addresses && !User.where("lower(email_address) IN (?)", addresses).exists?
      raise "A portfolio email is already in use. No accounts have been changed."
    end

    @owner = create_at(User, @club.created_at - 5.minutes, name: "Andrew Stoneman", email_address: @email, **@login)
    @members = [ join(@owner, :owner, @club.created_at) ]
    @founding_entry = log(@club.created_at, @owner, "organization.created", @club, "started Buckeye Vinyl Society.")

    fair = link("Student Involvement Fair", -124, 40, -75)
    poster = link("Ohio Union bulletin board", -74, 20, 30)
    swap = link("Record swap sign-up sheet", -24, 12, 14)

    ROSTER.each_with_index do |(name, handle, days, role), index|
      time = at(-days, @random.rand(10..21), @random.rand(0..59))
      user = create_at(User, time - 2.minutes, name: name, email_address: "#{handle}@example.org", password: SecureRandom.hex(24))
      membership = join(user, role || :member, time)
      @members << membership
      source = [ swap, poster, fair ].find { |link| link.created_at < time }
      source.update_columns(uses_count: source.uses_count + 1, updated_at: [ source.updated_at, time ].max)
      log(time, user, "member.joined_recruitment_link", membership, "joined through #{source.label}.")
      next unless role

      promoted = at(-106 + index, 18, 32)
      membership.update_columns(updated_at: promoted)
      log(promoted, @owner, "member.role_changed", membership, "changed #{name} from member to #{role}.")
    end
    @maya, @elliot, @simone, @ben, @rosa = @members[1..5].map(&:user)
  end

  def join(user, role, time)
    create_at(Membership, time, user: user, organization: @club, role: role,
      announcement_emails_enabled: false, event_reminder_emails_enabled: false, recruitment_emails_enabled: false)
  end

  def link(label, day, limit, expires)
    link = create_at(OrganizationJoinLink, at(day, 14), organization: @club, created_by: @owner,
      label: label, max_uses: limit, expires_at: at(expires, 22))
    log(link.created_at, @owner, "recruitment_link.created", link, "created the #{label} recruitment link.")
    link
  end

  def invitations!
    INVITES.zip([ @maya, @owner, @simone ], [ at(-4, 16, 25), at(-2, 13, 44), at(-1, 17, 28) ]).each do |email, actor, time|
      invitation = create_at(Invitation, time, organization: @club, invited_by: actor,
        role: :member, email: email, expires_at: time + Invitation::DEFAULT_EXPIRATION)
      log(time, actor, "member.invited", invitation, "invited #{email} as a member.")
    end
  end

  def gatherings!
    # Skip the winter closure for in-person meetings. Keep one recent
    # listening discussion online so roll call is still useful during breaks.
    first = next_meeting(@today + 2, :wednesday)
    saturday = next_meeting(first, :saturday)
    clinic = next_meeting(saturday, :thursday)

    @listening = gathering(first, 19, @maya, "Listening night: Songs in the Key of Life", "Ohio Union, Maudine Cow Room",
      "Maya found a copy with the little bonus 45 still in the sleeve. We’ll play the first LP straight through, " \
      "take a break for pizza, then see how much of the second one we can fit in. Bring a few bucks if you want a slice.",
      30, [ 23, 5, 2 ], posted: -9, duration: 135)
    @outing = gathering(saturday, 12, @rosa, "Crate digging at Used Kids", "Meet at the Wexner Center",
      "Meet by the High Street entrance. We’ll take the bus up together and split off in the shop. " \
      "The challenge is to find something for under $8 that nobody else has heard.",
      18, [ 13, 6, 4 ], posted: -6, owner_reply: :maybe)
    gathering(clinic, 18, @ben, "Turntable tune-up", "Ohio Union, Rosa M. Ailabouni Room",
      "Bring the table that keeps skipping and a photo of the label on the back. Ben has a tracking force scale " \
      "and a spare belt. If you’re still shopping for your first setup, come try ours.",
      12, [ 9, 3, 5 ], posted: -3)

    discussion = @today - 2
    discussion -= 2 if [ [ 12, 25 ], [ 1, 1 ] ].include?([ discussion.month, discussion.day ])
    gathering(discussion, 20, @elliot, "Album club: In Rainbows", "Club voice channel",
      "Cue up your own copy at eight. We’ll pause at the side break to compare notes on the track order.",
      nil, [ 19, 4, 3 ], record: false)

    past_gatherings!
  end

  def past_gatherings!
    date = previous_meeting(@today - 6, :thursday)
    @swap = gathering(date, 19, @simone, "The $5 record swap", "Ohio Union, Great Hall",
      "One crate for trades, one for giveaways. Please put your initials on anything you want back.", 32, [ 24, 3, 2 ])

    # Weekday, host, title, room, notes, capacity and RSVP totals (yes, maybe, no).
    past = [
      [ :wednesday, @owner, "Blue Note listening night", "Ohio Union, Maudine Cow Room",
        "We’ve got two pressings of Blue Train. Let’s see who can tell which one is which from the back row.", 28, [ 19, 4, 3 ] ],
      [ :saturday, @rosa, "High Street record run", "South Oval",
        "Meet by the Union steps. We’ll walk down High to Magnolia Thunderpussy and grab lunch on the way back.", 18, [ 14, 2, 4 ] ],
      [ :tuesday, @ben, "How to clean a thrift store find", "Ohio Union, Barbie Tootle Room",
        "Bring one dusty LP and an old towel. We’ll do a before and after listen on the club deck.", 16, [ 13, 4, 3 ] ],
      [ :wednesday, @maya, "Album club: The Miseducation of Lauryn Hill", "Ohio Union, Maudine Cow Room",
        "Listen through once before we meet. Pick a song you’d put on a mix for someone who’s never heard the album.", 30, [ 21, 3, 1 ] ],
      [ :sunday, @elliot, "Sleeve art sketch afternoon", "Thompson Library, ground floor",
        "Bring a cover you love. We’ll trade jackets and sketch what we think the record sounds like.", 20, [ 12, 3, 3 ] ],
      [ :thursday, @ben, "Setting up the club turntable", "Ohio Union, Barbie Tootle Room",
        "Help us balance the tonearm and sort out the hum in the left speaker before the next listening night.", 15, [ 11, 5, 2 ] ],
      [ :wednesday, @owner, "The first record you bought", "Ohio Union, Great Hall",
        "Bring the first record you paid for with your own money. Nobody gets to skip the embarrassing ones.", 30, [ 20, 2, 2 ] ]
    ]
    past.each do |weekday, host, title, location, description, capacity, replies|
      date = previous_meeting(date, weekday)
      gathering(date, date.on_weekend? ? 13 : 19, host, title, location, description, capacity, replies)
    end
  end

  def previous_meeting(date, weekday)
    date = (date - 3).prev_occurring(weekday)
    date -= 7 while winter_break?(date)
    date
  end

  def next_meeting(date, weekday)
    date = date.next_occurring(weekday)
    date += 7 while winter_break?(date)
    date
  end

  def winter_break?(date)
    (date.month == 12 && date.day >= 18) || (date.month == 1 && date.day <= 4)
  end

  def gathering(date, hour, host, title, location, description, capacity, replies,
    posted: nil, duration: 90, owner_reply: :attending, record: true)
    start = date.in_time_zone.change(hour: hour)
    time = at(posted || (date - @today).to_i - 8, 16, @random.rand(0..59))
    event = create_at(Event, time, organization: @club, created_by: host, title: title, location: location,
      description: description, capacity: capacity, starts_at: start, ends_at: start + duration.minutes,
      rsvp_deadline: start - 1.day)
    log(time, host, "event.created", event, "added #{title} to the calendar.")
    responses(event, replies, owner_reply, record)
    event
  end

  def responses(event, counts, owner_reply, record)
    # Keep the host and owner in the mix. Nobody can respond before joining.
    cutoff = [ event.rsvp_deadline, at(-1, 18, 45) ].min
    eligible = @members.select { |member| member.created_at < cutoff - 1.hour }
    host = eligible.find { |member| member.user == event.created_by }
    owner = @members.first
    others = (eligible - [ host, owner ]).shuffle(random: @random)
    yes, maybe, no = counts
    attending = [ host ]
    tentative = []
    (owner_reply == :maybe ? tentative : attending) << owner unless host == owner
    attending.concat(others.shift(yes - attending.size))
    tentative.concat(others.shift(maybe - tentative.size))
    declined = others.shift(no)
    answers = { attending: "is coming to", maybe: "might make it to", not_attending: "can’t make it to" }
    { attending: attending, maybe: tentative, not_attending: declined }.each do |status, people|
      people.each do |member|
        earliest = [ event.created_at, member.created_at ].max + 5.minutes
        time = earliest + @random.rand((cutoff - earliest).to_i).seconds
        response = create_at(Rsvp, time, event: event, membership: member, status: status)
        log(time, member.user, "rsvp.changed", response, "#{answers.fetch(status)} “#{event.title}.”")
      end
    end
    roll_call(event, eligible, attending, tentative) if record && event.past?
  end

  def roll_call(event, eligible, attending, tentative)
    host = event.created_by
    # One or two no-shows, a few walk-ins and a mix of on-time and late arrivals.
    present = attending.take(attending.size - @random.rand(1..2)) + tentative.take(@random.rand(1..3))
    late = present.drop(2).sample(@random.rand(1..3), random: @random)
    excused = (eligible - present).sample(@random.rand(1..3), random: @random)
    eligible.each_with_index do |member, index|
      status, minutes = if late.include?(member)
        [ :late, @random.rand(12..29) ]
      elsif present.include?(member)
        [ :present, @random.rand(0..8) ]
      elsif excused.include?(member)
        [ :excused, nil ]
      else
        [ :absent, nil ]
      end
      check_in = minutes && event.starts_at + minutes.minutes
      time = check_in || event.ends_at + (index * 12).seconds
      mark = create_at(AttendanceRecord, time, event: event, membership: member,
        status: status, marked_by: host, checked_in_at: check_in)
      log(time, host, "attendance.marked", mark, "marked #{member.user.name} #{status} for #{event.title}.")
    end
  end

  def bulletin!
    night = @listening.starts_at.strftime("%A, %B %-d")
    notice(@maya, -1, 19, 12, "We found the bonus 45",
      "The Stevie Wonder set is complete! Maudine Cow Room, #{night} at 7 pm. " \
      "RSVP so I know how much pizza to order.", pinned: true)
    notice(@simone, -3, 20, 5, "Meet us outside the Wex",
      "For the Used Kids trip, we’re meeting on the High Street side at noon. " \
      "If you’re coming straight from work, just meet us at the shop. Rosa will have the red tote.",
      audience: :event_rsvps, target_event: @outing)
    notice(@owner, -6, 12, 48, "Does anyone have a spare headshell?",
      "The little plastic tab on ours finally snapped. If you’ve got an extra one that fits a Technics, " \
      "could we borrow it for the next listening night? I’ll pick it up anywhere on campus.")
    notice(@elliot, -11, 17, 23, "Two left speakers in the closet",
      "Before anyone hauls both boxes across the Oval again, the right speaker is in the gray case. " \
      "I put blue tape on the handle.", audience: :officers)
    notice(@simone, (@swap.starts_at.to_date - @today).to_i - 4, 14, 37, "One more crate for the swap",
      "I’ve got room for one more milk crate in my car. If you live north of Lane and don’t want to carry yours all the way to the Union, let me know.")
    notice(@owner, -24, 11, 9, "The loaner crate is back",
      "I put fresh inner sleeves on everything and tucked a checkout sheet inside the lid. " \
      "Take a record home for a week and write down what you thought of it. Short reviews are fine.")
  end

  def notice(author, days, hour, minute, title, body, audience: :all_members, **options)
    time = at(days, hour, minute)
    post = create_at(Announcement, time, organization: @club, title: title, body: body, author: author,
      status: :published, published_at: time, audience: audience, **options)
    log(time, author, "announcement.published", post, "published “#{title}”")
  end
end
