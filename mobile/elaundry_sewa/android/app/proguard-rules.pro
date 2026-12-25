# Razorpay's checkout (razorpay_flutter), from Razorpay's own instructions. Without these, a shrunk
# release build can't call back into the app when a payment ends.
-keepattributes *Annotation*
-dontwarn com.razorpay.**
-keep class com.razorpay.** {*;}
-optimizations !method/inlining/
-keepclasseswithmembers class * {
  public void onPayment*(...);
}
