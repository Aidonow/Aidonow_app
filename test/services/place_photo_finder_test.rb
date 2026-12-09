require "test_helper"

class PlacePhotoFinderTest < ActiveSupport::TestCase
  LYON = { latitude: 45.7640, longitude: 4.8357 }.freeze

  test "the same place under two names shares a word that is not generic" do
    assert PlacePhotoFinder.same_name?("Orsay Museum", "Musée d'Orsay")
    assert PlacePhotoFinder.same_name?("Basilica of Notre-Dame de Fourvière", "Basilique Notre-Dame de Fourvière")
    assert PlacePhotoFinder.same_name?("Trattoria da Enzo", "Da Enzo al 29")
  end

  test "another place, or only generic words in common, is not the same name" do
    assert_not PlacePhotoFinder.same_name?("City Museum", "Musée des Beaux-Arts")
    assert_not PlacePhotoFinder.same_name?("Le Petit Bistro", "Bistro Régent")
    assert_not PlacePhotoFinder.same_name?("Le Bouchon Imaginaire", "Daniel et Denise Croix Rousse - Bouchon Lyonnais")
  end

  test "names in Vietnamese and other accented languages are compared without their accents" do
    assert PlacePhotoFinder.same_name?("Bãi biển Cửa Lò", "Cua Lo Beach")
    assert PlacePhotoFinder.same_name?("Bảo tàng Nghệ An", "Nghe An Museum")
    assert_equal %w[duong hoa].to_set, PlacePhotoFinder.words("Đường Hoa")
    assert_not PlacePhotoFinder.same_name?("Nhà hàng Sakura", "Nhà hàng Hải Sản"), "only « restaurant » in common"
  end

  test "a region allows places further from its centre than a city" do
    finder = PlacePhotoFinder.new(api_key: "test")
    viewport = ->(km) { { "low" => { "latitude" => 19.0, "longitude" => 104.0 },
                          "high" => { "latitude" => 19.0 + (km / 111.0), "longitude" => 104.0 } } }
    answer = nil
    finder.define_singleton_method(:search) { |*, **| answer }

    answer = { "location" => { "latitude" => 45.76, "longitude" => 4.83 }, "viewport" => viewport.(15) }
    assert_equal({ latitude: 45.76, longitude: 4.83, max_km: 30 }, finder.locate("Lyon"))
    answer = { "location" => { "latitude" => 19.15, "longitude" => 104.85 }, "viewport" => viewport.(259) }
    assert_equal 140, finder.locate("Nghe An province, Vietnam")[:max_km]

    province = { latitude: 19.15, longitude: 104.85, max_km: 140 }
    beach = { "id" => "x", "displayName" => { "text" => "Cua Lo Beach" }, "location" => { "latitude" => 18.81, "longitude" => 105.72 } }
    answer = beach
    assert finder.call("Bãi biển Cửa Lò", name: "Bãi biển Cửa Lò", near: province).found?, "about 100 km away, within the province"
    assert_match(/km from the destination/, finder.call("Bãi biển Cửa Lò", name: "Bãi biển Cửa Lò", near: province.merge(max_km: 30)).reason)
  end

  test "the city's name doesn't make two names the same" do
    assert_not PlacePhotoFinder.same_name?("Hippopotamus Orléans", "Remorquage Auto Orleans 45 INTERNATIONAL",
                                           city: "Orléans, France")
    assert PlacePhotoFinder.same_name?("Hippopotamus Orléans", "Hippopotamus Steakhouse", city: "Orléans, France")
    assert PlacePhotoFinder.same_name?("Le Lyonnais", "Le Lyonnais", city: "Lyon")
  end

  test "a place to eat has a Google food type" do
    assert PlacePhotoFinder.food?(%w[french_restaurant restaurant food point_of_interest])
    assert PlacePhotoFinder.food?(%w[cafe establishment])
    assert PlacePhotoFinder.food?(%w[steak_house_restaurant])
    assert_not PlacePhotoFinder.food?(%w[point_of_interest service establishment])
    assert_not PlacePhotoFinder.food?(%w[lodging])
  end

  test "a name made only of generic words can't be compared: the position decides" do
    assert PlacePhotoFinder.same_name?("Le Bar", "Hôtel Mercure")
  end

  test "distance between two places in km" do
    paris = { latitude: 48.8566, longitude: 2.3522 }
    assert_in_delta 392, PlacePhotoFinder.distance_km(LYON, paris), 5
    assert_in_delta 0, PlacePhotoFinder.distance_km(LYON, LYON), 0.001
  end

  test "without a key nothing is checked: the place is kept" do
    finder = PlacePhotoFinder.new(api_key: nil)
    assert_nil finder.locate("Lyon")
    assert_equal :unknown, finder.call("Café Comptoir Abel, Lyon", name: "Café Comptoir Abel").status
  end

  test "Google's place is rejected when far, under another name or closed for good" do
    finder = PlacePhotoFinder.new(api_key: "test")
    google = ->(name, lat, lng, status = "OPERATIONAL", types: nil) do
      { "id" => "ChIJx", "displayName" => { "text" => name }, "businessStatus" => status,
        "location" => { "latitude" => lat, "longitude" => lng }, "types" => types }.compact
    end
    check = lambda do |place, name, kind: nil|
      finder.define_singleton_method(:search) { |*, **| place } # Google's answer, without the network
      finder.call("#{name}, Lyon", name: name, near: LYON, kind: kind, city: "Lyon, France")
    end

    assert_equal "not on Google Maps", check.(nil, "Ghost Diner").reason
    assert_match(/392 km|39\d km/, check.(google.("Café Comptoir Abel", 48.8566, 2.3522), "Café Comptoir Abel").reason)
    assert_equal 'Google found "Musée des Beaux-Arts"', check.(google.("Musée des Beaux-Arts", 45.767, 4.834), "City Museum").reason
    assert_equal "closed for good", check.(google.("Café Comptoir Abel", 45.752, 4.827, "CLOSED_PERMANENTLY"), "Café Comptoir Abel").reason
    assert_equal 'Google found "Remorquage Lyon 69"',
                 check.(google.("Remorquage Lyon 69", 45.76, 4.83), "Hippopotamus Lyon").reason, "the city's name only"
    garage = google.("Garage Abel", 45.752, 4.827, types: %w[car_repair establishment])
    assert_equal 'Google found "Garage Abel", not a place to eat', check.(garage, "Café Abel", kind: "eat").reason
    assert check.(garage, "Abel Motors", kind: "activity").found?, "an activity can be any type of place"
    assert check.(google.("Café Comptoir Abel", 45.752, 4.827, types: %w[cafe food]), "Café Comptoir Abel", kind: "eat").found?

    found = check.(google.("Café Comptoir Abel", 45.752, 4.827), "Café Comptoir Abel")
    assert found.found?
    assert_equal({ google_place_id: "ChIJx", photo_url: nil, photo_attribution: nil, latitude: 45.752, longitude: 4.827 },
                 found.to_columns)
  end
end
