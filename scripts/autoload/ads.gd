extends Node
## Autoload "Ads": AdMob ads for viewers without a paid pass (iOS only).
##  - Rewarded: offered on the paywall, opens one channel for a while.
##  - Interstitial: after a replay ends, at most once every INTERSTITIAL_GAP.
##
## Uses the poing-studios AdMob plugin (native singleton "PoingGodotAdMob") and
## our ATT plugin. Order: consent form where required (UMP), SDK start, preload.
## The tracking prompt (ATT) comes right before the first ad, not at launch.
##
## Debug builds and exports with the custom feature "test_ads" (TestFlight) use
## Google's test units. The App Store build must be exported without it.

const REWARDED_UNIT := "ca-app-pub-6762072012517736/3550515429"
const INTERSTITIAL_UNIT := "ca-app-pub-6762072012517736/8905473404"
const TEST_REWARDED_UNIT := "ca-app-pub-3940256099942544/1712485313"
const TEST_INTERSTITIAL_UNIT := "ca-app-pub-3940256099942544/4411468910"
const PLUGIN := "PoingGodotAdMob"
const RETRY_SEC := 30.0
const CONSENT_TIMEOUT_SEC := 8.0
const INTERSTITIAL_GAP := 300  # seconds between full-screen ads
const ATT_AUTHORIZED := 3

var _started := false
var _form_showing := false
var _rewarded: RewardedAd = null
var _rewarded_loader: RewardedAdLoader = null
var _rewarded_loading := false
var _inter: InterstitialAd = null
var _inter_loader: InterstitialAdLoader = null
var _inter_loading := false
var _last_ad_at := 0
var _logged_failures := {}


func _ready() -> void:
	_last_ad_at = _now()  # No interstitial in the first minutes of a session.
	if available():
		get_tree().create_timer(0.8).timeout.connect(_request_consent)
	elif OS.get_name() == "iOS":
		push_warning("Ads: AdMob plugin missing in this iOS build")
		Analytics.log_event("ads_plugin_missing")


func available() -> bool:
	return OS.get_name() == "iOS" and Engine.has_singleton(PLUGIN)


func uses_test_ads() -> bool:
	return OS.is_debug_build() or OS.has_feature("test_ads")


## Calls done("rewarded" | "skipped" | "unavailable") exactly once.
func show_rewarded(done: Callable) -> void:
	if _rewarded == null:
		done.call("unavailable")
		_load_rewarded()
		return
	var ad := _rewarded
	_rewarded = null
	var earned := [false]
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = func(_item: RewardedItem) -> void: earned[0] = true
	_present("rewarded", ad, func() -> void: ad.show(listener), func(shown: bool) -> void:
		done.call("unavailable" if not shown else ("rewarded" if earned[0] else "skipped"))
		_load_rewarded())


## Shows an interstitial when one is due, then calls done() exactly once.
func show_interstitial(done: Callable) -> void:
	if not interstitial_due(Store.has_paid_pass(), _now() - _last_ad_at) or _inter == null:
		done.call()
		_load_interstitial()
		return
	var ad := _inter
	_inter = null
	_present("interstitial", ad, func() -> void: ad.show(), func(_shown: bool) -> void:
		if done.is_valid():
			done.call()
		_load_interstitial())


static func interstitial_due(paid: bool, seconds_since_last_ad: int) -> bool:
	return not paid and seconds_since_last_ad >= INTERSTITIAL_GAP


func _present(kind: String, ad: Object, show_ad: Callable, closed: Callable) -> void:
	var finished := [false]
	var finish := func(shown: bool) -> void:
		if finished[0]:
			return
		finished[0] = true
		AudioServer.set_bus_mute(0, false)
		_last_ad_at = _now()
		ad.destroy()
		closed.call(shown)
	var callbacks := FullScreenContentCallback.new()
	callbacks.on_ad_dismissed_full_screen_content = func() -> void: finish.call(true)
	callbacks.on_ad_failed_to_show_full_screen_content = func(error: AdError) -> void:
		_log_failure("ad_show_failed", kind, error)
		finish.call(false)
	ad.full_screen_content_callback = callbacks
	await _ask_tracking()
	AudioServer.set_bus_mute(0, true)
	Analytics.log_event("ad_shown", {"format": kind})
	show_ad.call()


func _request_consent() -> void:
	get_tree().create_timer(CONSENT_TIMEOUT_SEC).timeout.connect(func() -> void:
		if not _form_showing:
			_start())
	var info := UserMessagingPlatform.consent_information
	info.update(ConsentRequestParameters.new(),
		func() -> void:
			if info.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED \
					and info.get_is_consent_form_available():
				UserMessagingPlatform.load_consent_form(
					func(form: ConsentForm) -> void:
						_form_showing = true
						form.show(func(_error: FormError) -> void: _start()),
					func(_error: FormError) -> void: _start())
			else:
				_start(),
		func(_error: FormError) -> void: _start())


func _start() -> void:
	if _started:
		return
	_started = true
	MobileAds.set_request_configuration(RequestConfiguration.new())
	var on_init := OnInitializationCompleteListener.new()
	on_init.on_initialization_complete = func(_status: InitializationStatus) -> void:
		_load_rewarded()
		_load_interstitial()
	MobileAds.initialize(on_init)


## iOS remembers the answer, so the prompt appears once.
func _ask_tracking() -> void:
	if not Engine.has_singleton("ATT"):
		return
	var att := Engine.get_singleton("ATT")
	# iOS ignores a request made while the app is not active yet, so try again.
	for attempt in 3:
		if int(att.get_status()) != 0:
			break
		att.request()
		while att.is_requesting():
			await get_tree().create_timer(0.25).timeout
		if int(att.get_status()) == 0:
			await get_tree().create_timer(1.0).timeout
	Analytics.set_ad_personalization(int(att.get_status()) == ATT_AUTHORIZED)


func _load_rewarded() -> void:
	if not _started or _rewarded_loading or _rewarded != null:
		return
	_rewarded_loading = true
	if _rewarded_loader == null:
		_rewarded_loader = RewardedAdLoader.new()
	var callback := RewardedAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: RewardedAd) -> void:
		_rewarded_loading = false
		_rewarded = ad
	callback.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_rewarded_loading = false
		_log_failure("ad_load_failed", "rewarded", error)
		get_tree().create_timer(RETRY_SEC).timeout.connect(_load_rewarded)
	var unit := TEST_REWARDED_UNIT if uses_test_ads() else REWARDED_UNIT
	_rewarded_loader.load(unit, AdRequest.new(), callback)


func _load_interstitial() -> void:
	if not _started or _inter_loading or _inter != null or Store.has_paid_pass():
		return
	_inter_loading = true
	if _inter_loader == null:
		_inter_loader = InterstitialAdLoader.new()
	var callback := InterstitialAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_inter_loading = false
		_inter = ad
	callback.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_inter_loading = false
		_log_failure("ad_load_failed", "interstitial", error)
		get_tree().create_timer(RETRY_SEC).timeout.connect(_load_interstitial)
	var unit := TEST_INTERSTITIAL_UNIT if uses_test_ads() else INTERSTITIAL_UNIT
	_inter_loader.load(unit, AdRequest.new(), callback)


## Loading is retried often, so each failure code is sent once per run.
func _log_failure(event_name: String, kind: String, error: AdError) -> void:
	var code := error.code if error != null else -1
	var key := "%s:%s:%d" % [event_name, kind, code]
	if _logged_failures.has(key):
		return
	_logged_failures[key] = true
	print("Ads: %s %s, code %d: %s" % [kind, event_name, code, error.message if error != null else ""])
	Analytics.log_event(event_name, {"format": kind, "code": code})


func _now() -> int:
	return int(Time.get_unix_time_from_system())
