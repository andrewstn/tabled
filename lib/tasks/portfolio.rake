namespace :seed do
  desc "Build or refresh Buckeye Vinyl Society in the isolated local portfolio database"
  task :portfolio, [ :mode ] => :environment do |_, args|
    require Rails.root.join("script/portfolio_seed")
    PortfolioSeed.new.run!(refresh: args[:mode] == "refresh")
    puts "Buckeye Vinyl Society is ready. Sign in with your portfolio owner credentials."
  end

  namespace :portfolio do
    desc "Remove only the generated Buckeye Vinyl Society records"
    task remove: :environment do
      require Rails.root.join("script/portfolio_seed")
      PortfolioSeed.new.run!(remove: true)
      puts "No generated portfolio workspace remains."
    end
  end
end
