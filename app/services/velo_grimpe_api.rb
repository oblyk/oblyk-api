class VeloGrimpeApi
  def self.oblyk_get_id(crag_id)
    response = RestClient.get(
      "https://velogrimpe.fr/api/public/oblyk-get-id.php",
      Authorization: ENV.fetch("VELO_GRIMPE_AUTHORIZATION", nil),
      params: { oblyk_id: crag_id }
    )

    velo_grimpe_crags = JSON.parse(response.body)

    velo_grimpe_crags.each do |velo_grimpe_crag|
      velo_grimpe_crag["link"] = "https://www.velogrimpe.fr/falaise.php?falaise_id=#{velo_grimpe_crag["id"]}"
    end
    velo_grimpe_crags
  rescue StandardError
    nil
  end
end
