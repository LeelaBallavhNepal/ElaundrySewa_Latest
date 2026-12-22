using System.ComponentModel.DataAnnotations;

namespace ELaundry.Web.Data
{
    public enum ProblemType { Damaged, Missing, NotClean, Late, WrongCharge, Other }

    public enum ProblemStatus { Open, InReview, Resolved, Rejected }

    /// <summary>
    /// A customer's report of something wrong with an order. The laundry that took the order and the admins see it,
    /// reply and close it. A refund or other compensation is decided by people and written in the resolution: nothing pays out by itself.
    /// </summary>
    public class ProblemReport
    {
        public Guid Id { get; set; }
        public Guid OrderId { get; set; }
        [MaxLength(450)] public string CustomerId { get; set; } = "";
        /// <summary>The laundry that had the order when it was reported.</summary>
        [MaxLength(450)] public string? LaundryId { get; set; }
        public ProblemType Type { get; set; }
        [MaxLength(1000)] public string Note { get; set; } = "";
        /// <summary>Names of the affected items from the order, one per line. Null when the problem isn't about particular items.</summary>
        [MaxLength(1000)] public string? Items { get; set; }
        public ProblemStatus Status { get; set; }
        /// <summary>What was decided, for the customer, including any refund or compensation agreed.</summary>
        [MaxLength(1000)] public string? Resolution { get; set; }
        public DateTime CreatedUtc { get; set; }
        public DateTime UpdatedUtc { get; set; }
        [MaxLength(450)] public string? UpdatedById { get; set; }

        public List<ProblemPhoto> Photos { get; set; } = new();
        public List<ProblemMessage> Messages { get; set; } = new();
    }

    public class ProblemPhoto
    {
        public Guid Id { get; set; }
        public Guid ReportId { get; set; }
        public byte[] Data { get; set; } = Array.Empty<byte>();
        [MaxLength(40)] public string ContentType { get; set; } = "";
        public DateTime At { get; set; }
    }

    /// <summary>A reply on a report, from the customer, the laundry or an admin.</summary>
    public class ProblemMessage
    {
        public Guid Id { get; set; }
        public Guid ReportId { get; set; }
        [MaxLength(450)] public string ByUserId { get; set; } = "";
        /// <summary>customer, laundry or admin.</summary>
        [MaxLength(10)] public string Role { get; set; } = "";
        [MaxLength(1000)] public string Text { get; set; } = "";
        public DateTime At { get; set; }
    }
}
