import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:totalpay_checkout_sdk/src/totalpay_sdk.dart';
import 'package:webview_flutter/webview_flutter.dart';

enum TotalPayCheckoutStatus { success, cancel }

class TotalPayCheckoutResult {
  final TotalPayCheckoutStatus status;
  final String? paymentId;
  final String? transactionId;
  final String? orderId;
  final String? hash;
  final String? rawUrl;

  const TotalPayCheckoutResult({required this.status, this.paymentId, this.transactionId, this.rawUrl, this.orderId, this.hash});

  Map<String, dynamic> toJson() => {
        'status': status.toString(),
        'paymentId': paymentId,
        'transactionId': transactionId,
        'orderId': orderId,
        'hash': hash,
        'rawUrl': rawUrl,
      };
}

class CheckoutWebView extends StatefulWidget {
  final String checkoutUrl;
  final String? cookieHeader;
  final String successUrl;
  final String cancelUrl;

  const CheckoutWebView({
    super.key,
    required this.checkoutUrl,
    this.cookieHeader,
    required this.successUrl,
    required this.cancelUrl,
  });

  @override
  State<CheckoutWebView> createState() => _CheckoutWebViewState();
}

class _CheckoutWebViewState extends State<CheckoutWebView> {
  WebViewController? _controller;

  //late final WebViewController _controller;

  @override
  void initState() {
    super.initState();

    // Set cookie if available
    final cookieManager = WebViewCookieManager();
    if (widget.cookieHeader != null) {
      final parts = widget.cookieHeader!.split(';')[0].split('=');
      if (parts.length == 2) {
        final name = parts[0].trim();
        final value = parts[1].trim();

        cookieManager.setCookie(WebViewCookie(
          name: name,
          value: value,
          domain: 'checkout.totalpay.global',
          path: '/',
        ));
      }
    }

    // Debug print
    final url = widget.checkoutUrl;
    final hash = sha1.convert(utf8.encode(url)).toString();
    TotalPaySdk().debugLog("WebView URL: $url");
    TotalPaySdk().debugLog("Length: ${url.length}, SHA1: $hash");
    //print("WebView URL: $url");
    //print("Length: ${url.length}, SHA1: $hash");

    // Init WebView
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final navUrl = request.url;
            TotalPaySdk().debugLog("Navigating to: $navUrl");
            //print("Navigating to: $navUrl");

            // Detect success URL and return to app
            if (navUrl.startsWith(widget.successUrl)) {
              print("Success URL detected. Returning to app...");
              final result = _extractResultFromUrl(navUrl, TotalPayCheckoutStatus.success);
              Navigator.pop(context, result);
              return NavigationDecision.prevent;
            }

            // Detect cancel URL and return to app
            if (navUrl.startsWith(widget.cancelUrl)) {
              print("Cancel URL detected. Returning to app...");
              final result = _extractResultFromUrl(navUrl, TotalPayCheckoutStatus.cancel);
              Navigator.pop(context, result);
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(url));
  }

  TotalPayCheckoutResult _extractResultFromUrl(String url, TotalPayCheckoutStatus status) {
    final uri = Uri.tryParse(url);
    final query = uri?.queryParameters ?? const <String, String>{};

    final paymentId = query['payment_id'];
    final transactionId = query['trans_id'];
    final orderId = query['order_id'];
    final hash = query['hash'];

    return TotalPayCheckoutResult(status: status, paymentId: paymentId, transactionId: transactionId, rawUrl: url, orderId: orderId, hash: hash);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        if (_controller != null) {
          final canGoBack = await _controller!.canGoBack();
          if (canGoBack) {
            _controller!.goBack();
            return;
          }
        }

        if (!context.mounted) return;

        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cancel Payment?'),
            content: const Text('Are you sure you want to cancel the payment?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('No'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Yes'),
              ),
            ],
          ),
        );

        if (confirm == true && context.mounted) {
          Navigator.pop(context, const TotalPayCheckoutResult(status: TotalPayCheckoutStatus.cancel));
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Secure Payment')),
        body: _controller != null ? WebViewWidget(controller: _controller!) : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
