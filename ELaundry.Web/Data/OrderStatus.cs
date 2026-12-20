using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    public class Enums
    {
        public enum OrderStatus
        {
            [Display(Name = "In Progress")]
            InProgress,

            [Display(Name = "Address to be provided")]
            PendingAddress,

            [Display(Name = "Payment Pending")]
            ConfirmOrder,

            [Display(Name = "Order Confirmed")]
            Confirmed,

            [Display(Name = "Order Completed and has been Archived")]
            Completed,

            [Display(Name = "On your way for Pick-up")]
            ForPickup,

            [Display(Name = "On your way for Delivery")]
            InDelivery,

            [Display(Name = "Payment Failed")]
            PaymentFailed,

            // Appended: existing rows store these as numbers, so never reorder.
            [Display(Name = "Picked up")]
            PickedUp,

            [Display(Name = "Being washed")]
            Washing,

            [Display(Name = "Ready for delivery")]
            Ready,

            [Display(Name = "Cancelled")]
            Cancelled
        }

        public enum ItemType
        {
            MW,
            WW,
            DC,
            HI
        }
    }
}