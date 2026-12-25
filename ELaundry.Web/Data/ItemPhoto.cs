using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    /// <summary>
    /// A photo of clothes a customer sends with an order, so the laundry's count and the clothes' state can be checked
    /// against it later. The app uploads it first and names it on the order's lines; one photo can show several items.
    /// Items point to it with <see cref="Items.PhotoId"/>.
    /// </summary>
    public class ItemPhoto
    {
        public Guid Id { get; set; }
        /// <summary>The customer who took it. Only they can put it on an order.</summary>
        [MaxLength(450)] public string UserId { get; set; } = "";
        /// <summary>Null until the order it was sent with is placed.</summary>
        public Guid? OrderId { get; set; }
        public byte[] Data { get; set; } = Array.Empty<byte>();
        [MaxLength(40)] public string ContentType { get; set; } = "";
        public DateTime At { get; set; }
    }
}
