package com.aosolutions.winkel;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.util.Base64;
import android.util.Log;

import androidx.annotation.NonNull;

import com.android.billingclient.api.AcknowledgePurchaseParams;
import com.android.billingclient.api.BillingClient;
import com.android.billingclient.api.BillingClient.BillingResponseCode;
import com.android.billingclient.api.BillingClientStateListener;
import com.android.billingclient.api.BillingFlowParams;
import com.android.billingclient.api.BillingResult;
import com.android.billingclient.api.ConsumeParams;
import com.android.billingclient.api.PendingPurchasesParams;
import com.android.billingclient.api.ProductDetails;
import com.android.billingclient.api.Purchase;
import com.android.billingclient.api.QueryProductDetailsParams;
import com.android.billingclient.api.QueryPurchasesParams;
import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.RequestConfiguration;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONException;
import org.json.JSONObject;

import java.security.KeyFactory;
import java.security.Signature;
import java.security.spec.X509EncodedKeySpec;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Reclame, toestemming en aankopen. Alles hierin draait op de hoofdthread; signalen brengen het naar het spel. */
public class Winkel extends GodotPlugin {
    private static final String TAG = "Winkel";
    private final Handler main = new Handler(Looper.getMainLooper());

    private String filmId = "";
    private String betweenId = "";
    private boolean adsStarted = false;
    private boolean adsAsked = false;
    private RewardedAd film;
    private InterstitialAd between;
    private volatile boolean filmReady = false;
    private volatile boolean betweenReady = false;
    private volatile boolean privacyButton = false;
    private int filmTries = 0;
    private int betweenTries = 0;

    private BillingClient billing;
    private String playKey = "";
    private List<String> ids = new ArrayList<>();
    private final Map<String, ProductDetails> details = new HashMap<>();

    public Winkel(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return TAG;
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new HashSet<>();
        s.add(new SignalInfo("film_closed", Boolean.class));             // true = helemaal gezien
        s.add(new SignalInfo("between_closed"));
        s.add(new SignalInfo("prices", String.class));                   // {"id": "€ 1,99"}
        s.add(new SignalInfo("bought", String.class, String.class, Boolean.class));   // id, kenmerk, al eerder afgehandeld
        s.add(new SignalInfo("buy_stopped", Boolean.class));             // true = betaling loopt nog
        return s;
    }

    @Override
    public void onMainResume() {
        super.onMainResume();
        // Betaald in een andere app, of een betaling die nog liep: nu ophalen.
        main.post(this::findPurchases);
    }

    // --- reclame -------------------------------------------------------------------------

    /** Vraagt eerst toestemming waar dat moet, en haalt pas daarna reclame op. */
    @UsedByGodot
    public void startAds(String filmUnit, String betweenUnit) {
        main.post(() -> {
            Activity a = getActivity();
            if (a == null || adsAsked) return;
            adsAsked = true;
            filmId = filmUnit;
            betweenId = betweenUnit;
            ConsentInformation info = UserMessagingPlatform.getConsentInformation(a);
            info.requestConsentInfoUpdate(a, new ConsentRequestParameters.Builder().build(),
                    () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(a, error -> {
                        if (error != null) Log.w(TAG, "toestemming: " + error.getMessage());
                        loadIfAllowed(info);
                    }),
                    error -> {
                        Log.w(TAG, "toestemming: " + error.getMessage());
                        adsAsked = false;                // geen internet: later nog eens
                        loadIfAllowed(info);
                    });
        });
    }

    private void loadIfAllowed(ConsentInformation info) {
        privacyButton = info.getPrivacyOptionsRequirementStatus() == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
        Activity a = getActivity();
        if (adsStarted || a == null || !info.canRequestAds()) return;
        adsStarted = true;
        MobileAds.setRequestConfiguration(new RequestConfiguration.Builder()
                .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_PG).build());
        new Thread(() -> MobileAds.initialize(a, status -> main.post(() -> {
            loadFilm();
            loadBetween();
        }))).start();
    }

    private void loadFilm() {
        Activity a = getActivity();
        if (a == null || film != null) return;
        RewardedAd.load(a, filmId, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull RewardedAd ad) {
                film = ad;
                filmReady = true;
                filmTries = 0;
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError e) {
                main.postDelayed(Winkel.this::loadFilm, pause(filmTries++));
            }
        });
    }

    private void loadBetween() {
        Activity a = getActivity();
        if (a == null || between != null) return;
        InterstitialAd.load(a, betweenId, new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull InterstitialAd ad) {
                between = ad;
                betweenReady = true;
                betweenTries = 0;
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError e) {
                main.postDelayed(Winkel.this::loadBetween, pause(betweenTries++));
            }
        });
    }

    /** Steeds langer wachten na een mislukking: 15 seconden tot 8 minuten. */
    private static long pause(int tries) {
        return 15000L << Math.min(tries, 5);
    }

    @UsedByGodot
    public boolean isFilmReady() {
        return filmReady;
    }

    @UsedByGodot
    public boolean isBetweenReady() {
        return betweenReady;
    }

    @UsedByGodot
    public void showFilm() {
        main.post(() -> {
            RewardedAd ad = film;
            Activity a = getActivity();
            film = null;
            filmReady = false;
            if (ad == null || a == null) {
                emitSignal("film_closed", false);
                return;
            }
            boolean[] earned = {false};
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    emitSignal("film_closed", earned[0]);
                    loadFilm();
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError e) {
                    emitSignal("film_closed", false);
                    loadFilm();
                }
            });
            ad.show(a, reward -> earned[0] = true);
        });
    }

    @UsedByGodot
    public void showBetween() {
        main.post(() -> {
            InterstitialAd ad = between;
            Activity a = getActivity();
            between = null;
            betweenReady = false;
            if (ad == null || a == null) {
                emitSignal("between_closed");
                return;
            }
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    emitSignal("between_closed");
                    loadBetween();
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError e) {
                    emitSignal("between_closed");
                    loadBetween();
                }
            });
            ad.show(a);
        });
    }

    /** Moet er een knop zijn om je keuze later aan te passen? */
    @UsedByGodot
    public boolean needsPrivacyButton() {
        return privacyButton;
    }

    @UsedByGodot
    public void showPrivacy() {
        main.post(() -> {
            Activity a = getActivity();
            if (a != null) UserMessagingPlatform.showPrivacyOptionsForm(a, error -> loadIfAllowed(UserMessagingPlatform.getConsentInformation(a)));
        });
    }

    // --- aankopen ------------------------------------------------------------------------

    @UsedByGodot
    public void startShop(String[] products, String key) {
        main.post(() -> {
            Activity a = getActivity();
            if (a == null || billing != null) return;
            ids = java.util.Arrays.asList(products);
            playKey = key;
            billing = BillingClient.newBuilder(a)
                    .setListener((result, purchases) -> main.post(() -> {
                        if (result.getResponseCode() == BillingResponseCode.OK && purchases != null) {
                            for (Purchase p : purchases) handle(p, true);
                        } else if (result.getResponseCode() == BillingResponseCode.ITEM_ALREADY_OWNED) {
                            findPurchases();
                            emitSignal("buy_stopped", false);
                        } else {
                            emitSignal("buy_stopped", false);
                        }
                    }))
                    .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                    .enableAutoServiceReconnection()
                    .build();
            billing.startConnection(new BillingClientStateListener() {
                @Override
                public void onBillingSetupFinished(@NonNull BillingResult result) {
                    if (result.getResponseCode() != BillingResponseCode.OK) return;
                    main.post(() -> {
                        findProducts();
                        findPurchases();
                    });
                }

                @Override
                public void onBillingServiceDisconnected() {
                    // Maakt zelf opnieuw verbinding.
                }
            });
        });
    }

    private void findProducts() {
        List<QueryProductDetailsParams.Product> list = new ArrayList<>();
        for (String id : ids) {
            list.add(QueryProductDetailsParams.Product.newBuilder().setProductId(id).setProductType(BillingClient.ProductType.INAPP).build());
        }
        billing.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(list).build(), (result, found) -> main.post(() -> {
            if (result.getResponseCode() != BillingResponseCode.OK) return;
            JSONObject out = new JSONObject();
            for (ProductDetails d : found.getProductDetailsList()) {
                ProductDetails.OneTimePurchaseOfferDetails offer = d.getOneTimePurchaseOfferDetails();
                if (offer == null) continue;
                details.put(d.getProductId(), d);
                try {
                    out.put(d.getProductId(), offer.getFormattedPrice());
                } catch (JSONException ignored) {
                    // kan niet: de sleutel is nooit leeg
                }
            }
            emitSignal("prices", out.toString());
        }));
    }

    private void findPurchases() {
        if (billing == null || !billing.isReady()) return;
        if (details.isEmpty()) findProducts();
        billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build(), (result, purchases) -> main.post(() -> {
            if (result.getResponseCode() != BillingResponseCode.OK) return;
            for (Purchase p : purchases) handle(p, false);
        }));
    }

    /** now = net op kopen gedrukt; alleen dan melden we dat de betaling nog loopt. */
    private void handle(Purchase p, boolean now) {
        if (p.getPurchaseState() == Purchase.PurchaseState.PENDING) {
            if (now) emitSignal("buy_stopped", true);
            return;
        }
        if (p.getPurchaseState() != Purchase.PurchaseState.PURCHASED || !real(p)) return;
        for (String id : p.getProducts()) emitSignal("bought", id, p.getPurchaseToken(), p.isAcknowledged());
    }

    /** Komt de aankoop echt van Google? Zonder sleutel (nog geen Play Console) slaan we dit over. */
    private boolean real(Purchase p) {
        if (playKey.isEmpty()) return true;
        try {
            Signature check = Signature.getInstance("SHA1withRSA");
            check.initVerify(KeyFactory.getInstance("RSA").generatePublic(new X509EncodedKeySpec(Base64.decode(playKey, Base64.DEFAULT))));
            check.update(p.getOriginalJson().getBytes("UTF-8"));
            return check.verify(Base64.decode(p.getSignature(), Base64.DEFAULT));
        } catch (Exception e) {
            Log.w(TAG, "aankoop niet echt", e);
            return false;
        }
    }

    @UsedByGodot
    public void buy(String id) {
        main.post(() -> {
            ProductDetails d = details.get(id);
            Activity a = getActivity();
            if (billing == null || d == null || a == null) {
                emitSignal("buy_stopped", false);
                return;
            }
            List<BillingFlowParams.ProductDetailsParams> one = new ArrayList<>();
            one.add(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(d).build());
            BillingResult r = billing.launchBillingFlow(a, BillingFlowParams.newBuilder().setProductDetailsParamsList(one).build());
            if (r.getResponseCode() != BillingResponseCode.OK) emitSignal("buy_stopped", false);
        });
    }

    /** Het spel heeft alles gegeven en bewaard. again = mag nog eens gekocht worden. */
    @UsedByGodot
    public void finish(String token, boolean again) {
        main.post(() -> {
            if (billing == null) return;
            if (again) {
                billing.consumeAsync(ConsumeParams.newBuilder().setPurchaseToken(token).build(), (r, t) -> { });
            } else {
                billing.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build(), r -> { });
            }
        });
    }
}
